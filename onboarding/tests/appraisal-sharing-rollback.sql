-- Rollback test for migration 092 (share, update and withdraw a sent appraisal). Run with onboarding/tests/appraisal-sharing-rollback.js,
-- which puts the whole migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all.
-- Nothing is kept: no table, no function, no row. The output is ONE line, the exception message: "all checks passed | ..." or
-- "PROBLEMS: n | ...". Every cell of the table in onboarding/APPRAISAL-SHARING-PLAN.md is asked as that person, signed in as the
-- authenticated role (rb_probe below; whatever a probe does is undone before the next).
-- Needs 074 applied, and 028 to 072's person records (on live they are; on the stand-in, tests/appraisal-sharing-chain.sh).
-- Written to run as the practice run on LIVE (once Tim says "ready", never the builder). It reads what is there only to show it doesn't
-- change, and writes invented rows of its own (addresses "RB ... Sharing Street", emails at example.com), all undone by the final raise.
-- Nothing is emailed: the notify function sends, and this never calls it.
do $t$
declare out text := ''; bad text := ''; x text; j jsonb; e jsonb; n int; r record; k int := 0;
  was jsonb := jsonb_build_object('agent_appraisal_send', 'b73e166e10b181f6ffa57767c0a57706', 'agreement_appr_link_ok', '6fb9b74ad87c6dbc5f8970f82622e35e', 'appraisal_doc_opens_claim', 'f951dfe4cb78853c110e89a259c745ad',
    'appraisal_vendor_can_read', 'a6c8a87dc92a085e8d006cc1615af730', 'appraisal_vendor_ok', '5370c51d0d703b10aa6e5fc536e21651', 'vendor_appraisal_ask_update', '79a507a1e64400f6fdba2ad6110a3aac',
    'vendor_appraisal_doc_open', '4aa26bf9e4c74a79289e3bf24f791a28', 'vendor_appraisal_read', '6dbd55222ba9b134ace6ee6f46af484d', 'vendor_appraisals_mine', 'dfb4ffecfda058461dc3bc1919459dcf', 'vendor_doc_opens_mine', '86ebebe95af9b3250a28fe917111494f',
    'vendor_appraisal_proceed', '9b833f9f2687b63d31d881aae2650edb', 'vendor_sign', 'c238e913a2afd8069d44712dc00b8867', 'agent_sign_in_person', 'e12f8712a6efa5a26a5162303fbe2e4a', 'require_open', '8a9610389f64bd443d5510b4de353bdb');
  claim_was text := 'fac87d7a188eeae732dac60f381c5026';   -- claim_my_agreements: its body only (it is in no migration); its kind and grants are compared before and after
  full_an jsonb := jsonb_build_object('guide', '["0","1","2","3","4","5","6","7"]'::jsonb, 'acks', '["0","1","2","3","4","5","6","7","8","9","10"]'::jsonb);
  ag4 uuid; ag5 uuid; ag6 uuid; sh_old uuid; ask text;
  names text[]; others text; acl text; trg text; snaps text; snap_ids uuid[]; guard text;
  pid uuid; doc uuid; ph text; v1 uuid; v2 uuid; v3 uuid; s1 uuid; s2 uuid; s3 uuid; chain uuid; ag uuid; ag2 uuid; ag3 uuid; sh_sam uuid; sh_una uuid; sh_eve uuid; sh_pat uuid; pl uuid; plb uuid; plc uuid; wid uuid; m1 uuid; m2 uuid; c0 int; c1 int;
  mail text := E'Hello,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim'; seal1 text; cfg text; perma text;
  a_s text := 'list=own read=seller readv=seller readid=seller file=y doc=y docs=y pri=y pris=y prif=y proceed=y plan=y ask=current change=- share=y shares=y stop=y price=n tables=0 agent=0';
  a_no text := 'list=none read=- readv=- readid=- file=n doc=- docs=n pri=- pris=- prif=- proceed=- plan=- ask=- change=- share=- shares=- stop=- price=n tables=0 agent=0';
  a_sh text := 'list=shared read=shared readv=shared readid=shared file=y doc=y docs=y pri=- pris=- prif=- proceed=- plan=- ask=current change=y share=- shares=- stop=- price=n tables=0 agent=0';
  a_wd text := 'list=withdrawn read=notice readv=notice readid=notice file=n doc=- docs=n pri=- pris=- prif=- proceed=- plan=- ask=y change=- share=- shares=- stop=- price=n tables=0 agent=0';
  a_sg text := 'list=withdrawn read=notice readv=signed readid=signed file=y doc=y docs=y pri=- pris=- prif=- proceed=- plan=- ask=y change=- share=- shares=- stop=- price=n tables=0 agent=0';
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then raise exception 'STOPPED: the signing guard is not the one expected, so nothing was run'; end if;
  for r in select key, value from jsonb_each_text(was) loop
    select md5(pg_get_functiondef(p.oid)) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = r.key;
    if x is distinct from r.value then raise exception 'STOPPED: % here is not the one 092 was written from (md5 %), so nothing was run', r.key, coalesce(x, 'none'); end if;
  end loop;
  select string_agg(md5(prosrc), ',') into x from pg_proc where pronamespace = 'public'::regnamespace and proname = 'claim_my_agreements';
  if x is distinct from claim_was then raise exception 'STOPPED: claim_my_agreements here is not the one 092 was written from (md5 %), so nothing was run', coalesce(x, 'none'); end if;
  names := array(select key from jsonb_each_text(was)) || 'claim_my_agreements'::text;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (names);
  select string_agg(p.proname || coalesce(p.proacl::text, '') || p.proowner || p.prosecdef || p.prorettype::text || case when p.proname = 'require_open' then '' else p.provolatile::text end || coalesce(p.proconfig::text, ''), ',' order by p.proname) into acl from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (names);
  select md5(string_agg(tgrelid::regclass::text || tgname || tgenabled::text || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')), coalesce(array_agg(q.id), '{}') into snaps, snap_ids from public.appraisal_snapshots q;
  guard := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));

  $mig$__MIGRATION__$mig$;

  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (names)
     and p.proname not in ('guard_named_share', 'guard_share_mail', 'appraisal_owner_ok', 'appraisal_withdrawn', 'appraisal_signed_ok', 'appraisal_share_of', 'appraisal_reader_ok', 'share_until', 'share_hold', 'named_share_file', 'named_share_make', 'named_share_opens', 'agent_appraisal_shares_open',
       'vendor_appraisal_share', 'agent_appraisal_share', 'vendor_appraisal_shares', 'appraisal_share_stop', 'vendor_appraisal_change_ask', 'agent_named_shares_file', 'share_mail_mine', 'share_mail_take', 'share_mail_done', 'agent_share_mail_unstick', 'agent_appraisal_withdraw');
  if x is distinct from others then bad := bad || 'another function changed; '; end if;
  select string_agg(p.proname || coalesce(p.proacl::text, '') || p.proowner || p.prosecdef || p.prorettype::text || case when p.proname = 'require_open' then '' else p.provolatile::text end || coalesce(p.proconfig::text, ''), ',' order by p.proname) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (names);
  if x is distinct from acl then bad := bad || 'a replaced function''s grants or kind changed; '; end if;
  select md5(string_agg(tgrelid::regclass::text || tgname || tgenabled::text || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into x from pg_trigger where not tgisinternal and tgrelid not in ('public.named_shares'::regclass, 'public.appraisal_withdrawals'::regclass, 'public.appraisal_share_mail'::regclass);
  if x is distinct from trg then bad := bad || 'an existing trigger changed; '; end if;
  for r in select p.proname, p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('guard_named_share', 'guard_share_mail', 'appraisal_owner_ok', 'appraisal_withdrawn', 'appraisal_vendor_ok', 'appraisal_signed_ok',
      'appraisal_share_of', 'appraisal_reader_ok', 'share_until', 'share_hold', 'named_share_file', 'named_share_make', 'named_share_opens', 'share_mail_take', 'share_mail_done') loop
    if has_function_privilege('anon', r.oid, 'execute') or has_function_privilege('authenticated', r.oid, 'execute') then bad := bad || r.proname || ' can be called from outside; '; end if;
  end loop;
  for r in select p.proname, p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('vendor_appraisal_share', 'agent_appraisal_share', 'vendor_appraisal_shares', 'appraisal_share_stop', 'vendor_appraisal_change_ask',
      'agent_named_shares_file', 'agent_appraisal_shares_open', 'share_mail_mine', 'agent_share_mail_unstick', 'agent_appraisal_withdraw') loop
    if has_function_privilege('anon', r.oid, 'execute') or not has_function_privilege('authenticated', r.oid, 'execute') then bad := bad || r.proname || ' grants; '; end if;
  end loop;
  select count(*) into n from pg_class c where c.oid in ('public.named_shares'::regclass, 'public.appraisal_withdrawals'::regclass, 'public.appraisal_share_mail'::regclass) and c.relrowsecurity
    and not has_table_privilege('anon', c.oid, 'select') and not has_table_privilege('authenticated', c.oid, 'insert') and not has_table_privilege('authenticated', c.oid, 'update') and not has_table_privilege('authenticated', c.oid, 'delete');
  if n <> 3 then bad := bad || 'the new tables'' protection; '; end if;
  out := out || 'migration applied: only what it names changed, new internals callable by nobody, 3 tables protected; ';

  -- signs in as a person (rb-<name>@example.com, each with a fixed made-up user id)
  create function pg_temp.rb_as(who text) returns void language sql as $p$
    select set_config('request.jwt.claims', case when who = '' then '' else jsonb_build_object('sub', md5('rb092' || who)::uuid, 'email', 'rb-' || who || '@example.com', 'role', 'authenticated')::text end, true) $p$;
  -- asks everything as one person, as the authenticated role, then undoes whatever it did and answers in one line
  create function pg_temp.rb_probe(who text, p_chain uuid, p_snap uuid, p_ver int, p_path text, p_share uuid) returns text language plpgsql as $p$
  declare o text := ''; j jsonb; n int; q record; pr text; m int;
  begin
    perform pg_temp.rb_as(who); execute 'set local role authenticated';
    begin
      j := public.vendor_appraisals_mine();
      select case when y->>'withdrawn' = 'true' then 'withdrawn' when y ? 'shared_by' then 'shared' else 'own' end into o from jsonb_array_elements(j) y where y->>'chain_id' = p_chain::text;
      o := 'list=' || coalesce(o, 'none');
      for q in select * from (values ('read', 'select public.vendor_appraisal_read($1)'), ('readv', 'select public.vendor_appraisal_read($1, $3)'), ('readid', 'select public.vendor_appraisal_read($2)')) v(k, s) loop
        begin
          execute q.s into j using p_chain, p_snap, p_ver;
          o := o || ' ' || q.k || '=' || case when j->>'withdrawn' = 'true' then 'notice' else j->>'role' end;
          if j->>'withdrawn' = 'true' and (j ? 'content' or j ? 'plan' or j::text like '%5200%' or j::text like '%RB words%' or j::text like '%rbprivate%') then o := o || '(LEAK)'; end if;
          if j->>'role' in ('shared', 'signed') and (j->>'plan' is not null or j->>'prelisting_id' is not null) then o := o || '(LEAK)'; end if;
          if j->>'role' is not null and j->'content'->>'address' is null then o := o || '(EMPTY)'; end if;
        exception when others then o := o || ' ' || q.k || '=' || case when sqlerrm = 'Not found' then '-' else sqlerrm end; end;
      end loop;
      o := o || ' file=' || case when public.appraisal_vendor_can_read(p_snap, 'property-files', p_path) then 'y' else 'n' end;
      begin perform public.vendor_appraisal_doc_open(p_snap, 'rea_agency'); o := o || ' doc=y'; exception when others then o := o || ' doc=' || case when sqlerrm = 'Not found' then '-' else sqlerrm end; end;
      o := o || ' docs=' || case when public.vendor_doc_opens_mine(p_snap) then 'y' else 'n' end;
      -- figures copied into Questions before we meet, read straight from the table (before anything below makes one)
      select count(*) into n from public.prelistings l where l.appraisal->>'from_appraisal' = p_chain::text and (l.appraisal ? 'price' or l.appraisal ? 'method' or l.appraisal ? 'marketing');
      pr := case when n > 0 then 'y' else 'n' end;
      -- acting: "y" when it got past the door (even to be told something else), "-" when it was turned away
      for q in select * from (values ('pri', 'select public.vendor_priorities_read($1)::text'), ('pris', 'select public.vendor_priorities_save($1, ''rb_none'', ''{"text":"RB"}'')::text'), ('prif', 'select public.vendor_priorities_finish($1)::text'),
          ('proceed', 'select public.vendor_appraisal_proceed($1)::text'), ('plan', 'select public.vendor_appraisal_plan_save($1, ''{"sel":{"rb_item":1},"total":100}'')::text'), ('ask', 'select public.vendor_appraisal_ask_update($1)::text'),
          ('change', 'select public.vendor_appraisal_change_ask($1, ''RB change'')::text'), ('share', 'select public.vendor_appraisal_share($1, ''Rob Rbnew'', ''rb-new@example.com'', ''Family'')::text'),
          ('shares', 'select public.vendor_appraisal_shares($1)::text'), ('stop', 'select public.appraisal_share_stop($2)::text')) v(k, s) loop
        begin execute q.s using p_snap, p_share; o := o || ' ' || q.k || '=y';
        exception when others then o := o || ' ' || q.k || '=' || case when sqlerrm = 'Not found' then '-' when sqlerrm = 'This appraisal is still current' then 'current' when sqlerrm = 'That question isn''t on this appraisal' or sqlerrm like 'Tim has your earlier messages%' then 'y' else sqlerrm end; end;
      end loop;
      o := o || ' price=' || pr;
      select (select count(*) from public.appraisal_snapshots) + (select count(*) from public.appraisal_events) + (select count(*) from public.appraisal_mail) + (select count(*) from public.appraisal_vendor_plans) + (select count(*) from public.appraisal_doc_opens)
        + (select count(*) from public.appraisal_doc_mail) + (select count(*) from public.appraisal_priorities) + (select count(*) from public.appraisal_versions) + (select count(*) from public.named_shares) + (select count(*) from public.appraisal_withdrawals)
        + (select count(*) from public.appraisal_share_mail) + (select count(*) from storage.objects so where so.bucket_id in ('appraisal-media', 'appraisal-video', 'property-files', 'header-library')) into m;
      n := 0;
      for q in select * from (values ('select public.agent_appraisal_withdraw($1, 1, ''market'', ''RB'')::text'), ('select public.agent_appraisal_share($2, ''rb-ann@example.com'', ''Rob Rbnew'', ''rb-new@example.com'', ''Family'')::text'),
          ('select public.agent_appraisal_seal_check($2)::text'), ('select public.agent_named_shares_file()::text'), ('select public.agent_appraisal_shares_open($1)::text'), ('select public.agent_share_mail_unstick($1)::text'), ('select public.agent_appraisal_new_version($1)::text')) v(s) loop
        begin execute q.s using p_chain, p_snap; n := n + 1; exception when others then if sqlerrm <> 'Agent only' then n := n + 1; end if; end;
      end loop;
      o := o || ' tables=' || m || ' agent=' || n;
      raise exception using errcode = 'RB092', message = o;
    exception when sqlstate 'RB092' then o := sqlerrm; end;
    execute 'reset role'; perform pg_temp.rb_as('');
    return o;
  end $p$;

  -- ── the fixtures: three owners, a sent appraisal with a photo and the key documents ──
  insert into public.agents (email, name) values ('rb-gus@example.com', 'RB Agent');
  insert into public.properties (address) values ('RB 22 Sharing Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role, source) values (pid, 1, 'Ann Rbshare', 'Ann', 'rb-ann@example.com', 'owner', 'agreement'),
    (pid, 2, 'Bob Rbshare', 'Bob', 'rb-bob@example.com', 'owner', 'agreement'), (pid, 3, 'Fay Rbshare', 'Fay', 'rb-fay@example.com', 'owner', 'agreement');
  for r in select id, legal_name, email from public.property_people where property_id = pid loop
    if not exists (select 1 from public.person_links l where l.source = 'property_people' and l.source_id = r.id) then perform public.person_link('property_people', r.id, pid, r.legal_name, null, r.email, null, false, 'owner', true); end if;
  end loop;
  ph := 'properties/' || pid || '/photos/rb-front.jpg';
  insert into storage.objects (bucket_id, name, metadata) values ('property-files', ph, '{"size":1000,"mimetype":"image/jpeg","eTag":"\"rb\""}');
  insert into public.property_documents (property_id, kind, name, path, bucket, mime_type, room, source) values (pid, 'Photo', 'rb-front.jpg', ph, 'property-files', 'image/jpeg', 'Front', 'uploaded') returning id into doc;
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values
    (pid, 'RB v1', 'RB 22 Sharing Street, Rbvale', 'draft', '{"v":1}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}],"method":{"name":"Deadline sale"}}',
      jsonb_build_array('{"type":"para","text":"RB words."}'::jsonb, jsonb_build_object('type', 'home', 'photos', jsonb_build_array(doc::text)))) returning id into v1;
  perform pg_temp.rb_as('gus');
  j := public.agent_appraisal_send(v1, array['rb-ann@example.com', 'rb-bob@example.com', 'rb-fay@example.com'], 'Your appraisal: RB', mail, '{"whatChanged":"RB never on a first version"}');
  s1 := (j->>'snapshot_id')::uuid; chain := (j->>'chain_id')::uuid; seal1 := j->>'seal_sha256';
  if j->'share_mail_ids' <> '[]' or (select content ? 'whats_changed' from public.appraisal_snapshots where id = s1) then bad := bad || 'a first version has no "what''s changed" and no shares; '; end if;
  if not exists (select 1 from public.appraisal_snapshots where id = s1 and paths @> jsonb_build_array(jsonb_build_object('path', ph))) then bad := bad || 'the fixture''s photo isn''t in the copy; '; end if;

  -- ── sharing ──
  select count(*) into c0 from public.crm_contacts;
  perform pg_temp.rb_as('ann'); execute 'set local role authenticated';
  e := public.vendor_appraisal_share(s1, '  Sam   Rbtaylor ', 'RB-Sam@Example.com', 'Lawyer', 'Rb Law', 'Tell me what you think.');
  execute 'reset role'; sh_sam := (e->>'share_id')::uuid;
  select * into r from public.named_shares where id = sh_sam;
  if r.person_name <> 'Sam Rbtaylor' or r.person_email <> 'rb-sam@example.com' or r.copies <> array[s1] or r.shared_by_email <> 'rb-ann@example.com' or r.shared_by_name <> 'Ann' or r.subject_id <> chain
     or r.expires_at <> ((now() at time zone 'Pacific/Auckland')::date + 31)::timestamp at time zone 'Pacific/Auckland' or (e->>'until')::date <> (now() at time zone 'Pacific/Auckland')::date + 30 then bad := bad || 'the share as kept; '; end if;
  if (select count(*) from public.appraisal_share_mail where share_id = sh_sam and status = 'queued' and ((kind = 'share' and to_email = 'rb-sam@example.com') or (kind = 'share_note' and to_email = 'rb-ann@example.com'))) <> 2 then bad := bad || 'the share''s two emails; '; end if;
  if not exists (select 1 from public.appraisal_events where id = (e->>'event_id')::bigint and kind = 'shared' and actor = 'rb-ann@example.com' and notified_at is null and seen_at is null and detail->>'name' = 'Sam Rbtaylor') then bad := bad || 'Tim''s line for the share; '; end if;
  -- People: once, as the seller's lawyer, never marketed to
  select count(*) into c1 from public.crm_contacts;
  select count(*) into n from public.person_links l join public.crm_contacts c on c.id = l.contact_id join public.crm_property_links p on p.contact_id = c.id and p.property_id = pid and p.role = 'solicitor'
     join public.crm_relationships q on q.to_contact_id = c.id and q.relationship = 'lawyer' join public.person_links sl on sl.contact_id = q.from_contact_id and sl.source = 'property_people'
     where l.source = 'named_share' and l.source_id = sh_sam and c.marketing_consent = 'unknown' and c.organisation_name = 'Rb Law' and c.relationship <> 'lead';
  if c1 <> c0 + 1 or n <> 1 or r.filed_at is null then bad := bad || 'Sam in People once, as Ann''s lawyer (' || (c1 - c0) || ', ' || n || '); '; end if;
  -- refusals, each in plain words
  for r in select * from (values ('Sam Rbtaylor', 'rb-sam@example.com', 'Lawyer', 'can already open this'), ('Bob', 'rb-bob@example.com', 'Family', 'belongs to an owner'), ('Tim', 'rb-gus@example.com', 'Family', 'Tim''s own email'), ('Me', 'rb-ann@example.com', 'Family', 'belongs to an owner'),
      ('X', 'rb-x@example.com', 'Family', 'full name'), ('Xi and Yo Rb', 'rb-x@example.com', 'Family', 'One person at a time'), ('Xi www.rb.co', 'rb-x@example.com', 'Family', 'just their name'), ('Xi Rb', 'rb-x@example', 'Family', 'Check their email'),
      ('Xi Rb', 'rb-x@example.com, rb-y@example.com', 'Family', 'Check their email'), ('Xi Rb', 'rb-x@example.com', 'Real estate agent', 'Choose who they are')) v(nm, em, a, want) loop
    begin perform public.vendor_appraisal_share(s1, r.nm, r.em, r.a); bad := bad || 'shared with ' || r.nm || '; '; exception when others then if position(r.want in sqlerrm) = 0 then bad := bad || r.nm || ' refused as: ' || sqlerrm || '; '; end if; end;
  end loop;
  begin perform public.vendor_appraisal_share(s1, 'Xi Rb', 'rb-x@example.com', 'Family', '', 'See https://rb.example'); bad := bad || 'a link in a note; '; exception when others then if sqlerrm !~ 'web links' then bad := bad || sqlerrm || '; '; end if; end;
  perform pg_temp.rb_as('gus'); sh_una := (public.agent_appraisal_share(s1, 'rb-ann@example.com', 'Una Rbstopped', 'rb-una@example.com', 'Accountant')->>'share_id')::uuid;
  if exists (select 1 from public.appraisal_events where kind = 'shared' and detail->>'share_id' = sh_una::text and seen_at is null) then bad := bad || 'Tim''s own share waits on his list; '; end if;
  begin perform public.agent_appraisal_share(s1, 'rb-zed@example.com', 'Xi Rb', 'rb-x@example.com', 'Family'); bad := bad || 'Tim shared for a stranger; '; exception when others then null; end;
  perform pg_temp.rb_as('fay'); sh_pat := (public.vendor_appraisal_share(s1, 'Pat Rbformer', 'rb-pat@example.com', 'Family')->>'share_id')::uuid;
  -- one that ran out yesterday (time can't be waited for, and a share never changes)
  insert into public.named_shares (kind, subject_id, copies, property_id, person_name, person_email, person_as, shared_by_email, shared_by_name, made_by, created_at, expires_at)
    values ('appraisal', chain, array[s1], pid, 'Eve Rbended', 'rb-eve@example.com', 'Trustee', 'rb-ann@example.com', 'Ann', 'rb-ann@example.com', now() - interval '31 days', now() - interval '1 second') returning id into sh_eve;
  out := out || 'shared, filed in People once, the refusals said plainly; ';

  -- ── every cell, before anything is withdrawn ──
  x := pg_temp.rb_probe('ann', chain, s1, 1, ph, sh_sam); if x <> a_s then bad := bad || 'SELLER: ' || x || '; '; end if; k := k + 1;
  x := pg_temp.rb_probe('bob', chain, s1, 1, ph, sh_sam); if x <> a_s then bad := bad || 'CO-OWNER: ' || x || '; '; end if; k := k + 1;
  x := pg_temp.rb_probe('sam', chain, s1, 1, ph, sh_sam); if x <> a_sh then bad := bad || 'SHARED: ' || x || '; '; end if; k := k + 1;
  x := pg_temp.rb_probe('una', chain, s1, 1, ph, sh_sam); if x <> a_sh then bad := bad || 'SHARED BY TIM: ' || x || '; '; end if; k := k + 1;
  x := pg_temp.rb_probe('pat', chain, s1, 1, ph, sh_sam); if x <> a_sh then bad := bad || 'SHARED BY FAY: ' || x || '; '; end if; k := k + 1;
  x := pg_temp.rb_probe('eve', chain, s1, 1, ph, sh_sam); if x <> a_no then bad := bad || 'RUN OUT: ' || x || '; '; end if; k := k + 1;
  x := pg_temp.rb_probe('zed', chain, s1, 1, ph, sh_sam); if x <> a_no then bad := bad || 'STRANGER: ' || x || '; '; end if; k := k + 1;
  -- nobody signed in
  begin perform public.vendor_appraisal_read(chain); bad := bad || 'read with nobody signed in; '; exception when others then null; end;

  -- the visit: logged once an hour, with who they are; a document opened by a shared person is named in Tim's email
  perform pg_temp.rb_as('sam');
  j := public.vendor_appraisal_read(chain); e := public.vendor_appraisal_read(chain);
  select detail into x from public.appraisal_events where id = (j->>'event_id')::bigint;
  if e->>'event_id' is not null or x::jsonb->>'name' <> 'Sam Rbtaylor' or x::jsonb->>'share_id' <> sh_sam::text or j->'shared'->>'by' <> 'Ann' or (j->'shared'->>'until')::date <> (now() at time zone 'Pacific/Auckland')::date + 30 then bad := bad || 'Sam''s visit: ' || coalesce(x, 'none') || '; '; end if;
  if not public.appraisal_event_mine((j->>'event_id')::bigint) then bad := bad || 'Sam can''t tell Tim of his own visit; '; end if;
  insert into public.appraisal_doc_opens (snapshot_id, chain_id, property_id, item, title, actor, at) values (s1, chain, pid, 'rea_agency', 'RB guide', 'rb-sam@example.com', now() - interval '20 minutes');
  if public.appraisal_doc_opens_claim(s1, 'rb-sam@example.com')->>'who' is distinct from 'Sam Rbtaylor' then bad := bad || 'the document email''s name; '; end if;

  -- a change asked for: kept, to Tim and to Ann; capped at three a day
  e := public.vendor_appraisal_change_ask(s1, 'RB please check the floor area.');
  if not exists (select 1 from public.appraisal_events where id = (e->>'event_id')::bigint and kind = 'change_asked' and detail->>'text' = 'RB please check the floor area.' and seen_at is null)
     or not exists (select 1 from public.appraisal_share_mail where id = (e->'mail_ids'->>0)::uuid and kind = 'change' and to_email = 'rb-ann@example.com' and body = 'RB please check the floor area.') then bad := bad || 'the change asked for; '; end if;
  if public.vendor_appraisal_read(chain)->'shared'->'asked'->0->>'text' <> 'RB please check the floor area.' then bad := bad || 'Sam sees what he asked; '; end if;
  perform public.vendor_appraisal_change_ask(s1, 'RB two'); perform public.vendor_appraisal_change_ask(s1, 'RB three');
  begin perform public.vendor_appraisal_change_ask(s1, 'RB four'); bad := bad || 'a fourth change in a day; '; exception when others then null; end;

  -- the emails: only the person who made one may set it going, once; Tim any; stopped before it goes: not sent
  select id into m1 from public.appraisal_share_mail where share_id = sh_sam and kind = 'share'; select id into m2 from public.appraisal_share_mail where share_id = sh_una and kind = 'share';
  perform pg_temp.rb_as('zed'); if public.share_mail_mine(m1) then bad := bad || 'a stranger set an email going; '; end if;
  perform pg_temp.rb_as('sam'); if public.share_mail_mine(m1) then bad := bad || 'Sam set Ann''s email going; '; end if;
  perform pg_temp.rb_as('ann'); if not public.share_mail_mine(m1) or public.share_mail_mine(m2) then bad := bad || 'Ann''s own emails; '; end if;
  j := public.share_mail_take(m1);
  if j->>'to' <> 'rb-sam@example.com' or j->>'by' <> 'Ann' or j->>'note' <> 'Tell me what you think.' or (j->>'by_tim')::boolean or j::text ~ '(520,?000|RB words)' or public.share_mail_take(m1) is not null then bad := bad || 'the email taken once: ' || j::text || '; '; end if;
  if not public.share_mail_done(m1, true) or public.share_mail_done(m1, true) or public.share_mail_take(m1) is not null then bad := bad || 'the email sent once; '; end if;

  -- ── stopping: any owner it was sent to; at once; the person and nobody else ──
  perform pg_temp.rb_as('bob');
  j := public.vendor_appraisal_shares(s1);
  if jsonb_array_length(j->'people') <> 4 or j::text like '%example.com%' or not exists (select 1 from jsonb_array_elements(j->'people') p where p->>'name' = 'Sam Rbtaylor' and p->>'by' = 'Ann' and p->>'state' = 'live' and p->>'opened_at' is not null)
     or not exists (select 1 from jsonb_array_elements(j->'people') p where p->>'name' = 'Eve Rbended' and p->>'state' = 'ended') then bad := bad || 'Bob''s list of who can see it: ' || j::text || '; '; end if;
  perform public.appraisal_share_stop(sh_una);
  if public.appraisal_share_stop(sh_una)->>'already' <> 'true' then bad := bad || 'stopped twice; '; end if;
  x := pg_temp.rb_probe('una', chain, s1, 1, ph, sh_sam); if x <> a_no then bad := bad || 'STOPPED: ' || x || '; '; end if; k := k + 1;
  if public.share_mail_take(m2)->>'skip' is null then bad := bad || 'an email to someone stopped would have gone; '; end if;
  perform pg_temp.rb_as('ann'); if not exists (select 1 from jsonb_array_elements(public.vendor_appraisal_shares(s1)->'people') p where p->>'name' = 'Una Rbstopped' and p->>'state' = 'stopped' and p->>'stopped_by' = 'Bob') then bad := bad || 'who stopped it; '; end if;
  begin update public.named_shares set stopped_at = null, stopped_by = null where id = sh_una; bad := bad || 'a stopped share was opened again; '; exception when others then null; end;
  begin update public.named_shares set expires_at = now() + interval '1 year' where id = sh_eve; bad := bad || 'a share was made longer; '; exception when others then null; end;
  begin delete from public.named_shares where id = sh_eve; bad := bad || 'a share was deleted; '; exception when others then null; end;
  -- an owner set aside: they lose it, and so does the person they shared with
  update public.property_people set role = 'former' where property_id = pid and email = 'rb-fay@example.com';
  x := pg_temp.rb_probe('fay', chain, s1, 1, ph, sh_sam); if x <> a_no then bad := bad || 'FORMER: ' || x || '; '; end if; k := k + 1;
  x := pg_temp.rb_probe('pat', chain, s1, 1, ph, sh_sam); if x <> a_no then bad := bad || 'SHARED BY A FORMER OWNER: ' || x || '; '; end if; k := k + 1;
  -- five a day for a seller
  perform pg_temp.rb_as('bob');
  begin
    for n in 1 .. 6 loop perform public.vendor_appraisal_share(s1, 'Cap Rbcap', 'rb-cap' || n || '@example.com', 'Family'); end loop; bad := bad || 'no cap on sharing; ';
  exception when others then if sqlerrm !~ '(5 people in a day|6 people)' then bad := bad || 'the cap: ' || sqlerrm || '; '; end if; end;
  out := out || 'stopped, run out and former owners all closed; ';

  -- ── an updated version: Sam ticked, so he gets it; what's changed sealed as its own key; nobody else's days or copies change ──
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) select property_id, 'RB v2', address, 'draft', setup, fields, sections from public.appraisal_views where id = v1 returning id into v2;
  insert into public.appraisal_versions (appraisal_id, previous_id, chain_id, made_by) values (v2, v1, chain, 'rb-gus@example.com');
  perform pg_temp.rb_as('fay'); perform pg_temp.rb_as('ann'); sh_pat := (public.vendor_appraisal_share(s1, 'Kim Rbkept', 'rb-kim@example.com', 'Family')->>'share_id')::uuid;
  perform pg_temp.rb_as('gus');
  begin perform public.agent_appraisal_send(v2, array['rb-ann@example.com'], 'RB', mail, '{"whatChanged":"See www.rb.example"}'); bad := bad || 'a link in what''s changed; '; exception when others then if sqlerrm !~ 'What''s changed' then bad := bad || sqlerrm || '; '; end if; end;
  begin perform public.agent_appraisal_send(v2, array['rb-ann@example.com'], 'RB', mail, '{"whatChanged":"My commission is lower"}'); bad := bad || 'a fee in what''s changed; '; exception when others then if sqlerrm !~ 'What''s changed' then bad := bad || sqlerrm || '; '; end if; end;
  j := public.agent_appraisal_send(v2, array['rb-ann@example.com', 'rb-bob@example.com'], 'Updated: RB', mail, jsonb_build_object('whatChanged', 'The floor area is corrected.', 'shares', jsonb_build_array(sh_sam, sh_una, sh_eve, gen_random_uuid())));
  s2 := (j->>'snapshot_id')::uuid;
  if (select content->>'whats_changed' from public.appraisal_snapshots where id = s2) <> 'The floor area is corrected.' or not (public.agent_appraisal_seal_check(s2)->>'ok')::boolean or not (public.agent_appraisal_seal_check(s1)->>'ok')::boolean
     or (select seal_sha256 from public.appraisal_snapshots where id = s1) <> seal1 then bad := bad || 'the two seals; '; end if;
  if jsonb_array_length(j->'share_mail_ids') <> 1 or (select copies from public.named_shares where id = sh_sam) <> array[s1, s2] or (select copies from public.named_shares where id = sh_pat) <> array[s1]
     or (select expires_at from public.named_shares where id = sh_sam) <> ((now() at time zone 'Pacific/Auckland')::date + 31)::timestamp at time zone 'Pacific/Auckland' then bad := bad || 'who got version 2; '; end if;
  perform pg_temp.rb_as('sam'); j := public.vendor_appraisal_read(chain);
  if (j->>'version')::int <> 2 or j->'earlier'->0->>'version' <> '1' or (j->'newest'->>'version')::int <> 2 then bad := bad || 'Sam''s version 2; '; end if;
  perform pg_temp.rb_as('kim'); j := public.vendor_appraisal_read(chain);
  if (j->>'version')::int <> 1 or (j->'newest'->>'version')::int <> 1 or j::text like '%floor area is corrected%' then bad := bad || 'Kim keeps version 1 and isn''t told of 2; '; end if;
  begin perform public.vendor_appraisal_read(chain, 2); bad := bad || 'Kim opened version 2; '; exception when others then null; end;
  if public.appraisal_vendor_can_read(s2, 'property-files', ph) then bad := bad || 'Kim can have version 2''s photos; '; end if;
  perform pg_temp.rb_as('ann'); j := public.vendor_appraisal_read(chain);
  if (j->>'version')::int <> 2 or j->'earlier'->0->>'version' <> '1' then bad := bad || 'Ann''s earlier version; '; end if;
  begin perform public.vendor_appraisal_share(s1, 'Old Rbold', 'rb-old@example.com', 'Family'); bad := bad || 'an old version was shared; '; exception when others then if sqlerrm !~ 'newer version' then bad := bad || sqlerrm || '; '; end if; end;
  out := out || 'version 2 to those ticked only, both seals match; ';

  -- ── someone holding only the old version, shared with again: the same share, this copy too, 30 days from today, and emailed (all undone after) ──
  begin
    insert into public.named_shares (kind, subject_id, copies, property_id, person_name, person_email, person_as, note, shared_by_email, shared_by_name, made_by, created_at, expires_at)
      values ('appraisal', chain, array[s1], pid, 'Old Rbolder', 'rb-older@example.com', 'Lawyer', 'RB first note', 'rb-ann@example.com', 'Ann', 'rb-ann@example.com', now() - interval '20 days', now() + interval '10 days') returning id into sh_old;
    perform pg_temp.rb_as('ann'); j := public.vendor_appraisal_shares(s2);
    if not exists (select 1 from jsonb_array_elements(j->'people') p where p->>'id' = sh_old::text and p->>'state' = 'live' and p->>'current' = 'false' and p->>'version' = '1')
       or not exists (select 1 from jsonb_array_elements(j->'people') p where p->>'id' = sh_sam::text and p->>'current' = 'true' and p->>'version' = '2')
       or exists (select 1 from jsonb_array_elements(j->'people') p where p->>'state' <> 'live' and (p->>'current' = 'true' or p->>'version' is not null)) then bad := bad || 'the list doesn''t say who can open the current copy: ' || j::text || '; '; end if;
    perform pg_temp.rb_as('gus'); j := public.agent_appraisal_shares_open(chain);
    if j->sh_old::text->>'version' <> '1' or j->sh_sam::text->>'version' <> '2' or j ? sh_una::text or j ? sh_eve::text then bad := bad || 'Tim''s list of what each can open: ' || j::text || '; '; end if;
    -- six people hold a live share already: the seventh is refused, but someone counted once already is not
    select count(distinct person_email) into n from public.named_shares where subject_id = chain and stopped_at is null and expires_at > now();
    for n in n + 1 .. 6 loop insert into public.named_shares (kind, subject_id, copies, property_id, person_name, person_email, person_as, shared_by_email, made_by, expires_at) values ('appraisal', chain, array[s2], pid, 'Six Rbsix', 'rb-six' || n || '@example.com', 'Family', 'rb-ann@example.com', 'rb-gus@example.com', now() + interval '9 days'); end loop;
    perform pg_temp.rb_as('ann');
    begin perform public.vendor_appraisal_share(s2, 'Sev Rbseven', 'rb-seven@example.com', 'Family'); bad := bad || 'a seventh person; '; exception when others then if sqlerrm !~ '6 people' then bad := bad || sqlerrm || '; '; end if; end;
    -- by the other owner: a share of its own, which lives when Ann stops being an owner; hers is left as it was
    begin
      select count(*) into c0 from public.named_shares; cfg := (select to_jsonb(q)::text from public.named_shares q where q.id = sh_old);
      perform pg_temp.rb_as('bob'); e := public.vendor_appraisal_share(s2, 'Old Rbolder', 'rb-older@example.com', 'Lawyer', '', 'RB Bob''s note');
      if (e->>'share_id')::uuid = sh_old or (select count(*) from public.named_shares) <> c0 + 1 or (select to_jsonb(q)::text from public.named_shares q where q.id = sh_old) <> cfg
         or not exists (select 1 from public.named_shares where id = (e->>'share_id')::uuid and copies = array[s2] and shared_by_email = 'rb-bob@example.com') then bad := bad || 'the other owner''s share isn''t its own; '; end if;
      perform pg_temp.rb_as('older'); if public.vendor_appraisal_read(chain)->'shared'->>'by' <> 'Bob' or public.vendor_appraisal_read(chain, 1)->'shared'->>'by' <> 'Ann' or jsonb_array_length(public.vendor_appraisals_mine()) <> 1 then bad := bad || 'who shared each version; '; end if;
      perform public.vendor_appraisal_change_ask(s1, 'RB asked through Ann'); if public.vendor_appraisal_read(chain)->'shared'->'asked'->0->>'text' is distinct from 'RB asked through Ann' then bad := bad || 'what they asked for, seen from the other share; '; end if;
      perform pg_temp.rb_as('bob'); select count(*) into n from jsonb_array_elements(public.vendor_appraisal_shares(s2)->'people') p where p->>'name' = 'Old Rbolder' and p->>'current' = 'true' and p->>'opened_at' is not null; if n <> 2 then bad := bad || 'both shares in the list: ' || n || '; '; end if;
      update public.property_people set role = 'former' where property_id = pid and lower(email) = 'rb-ann@example.com';
      perform pg_temp.rb_as('older'); if public.vendor_appraisal_read(chain)->>'version' <> '2' then bad := bad || 'the other owner''s share went with Ann; '; end if;
      begin perform public.vendor_appraisal_read(chain, 1); bad := bad || 'Ann''s share outlived her; '; exception when others then null; end;
      perform pg_temp.rb_as('bob'); perform public.appraisal_share_stop((e->>'share_id')::uuid);
      if exists (select 1 from public.named_shares where person_email = 'rb-older@example.com' and stopped_at is null) then bad := bad || 'stopping one left the other; '; end if;
      raise exception using errcode = 'RB095';
    exception when sqlstate 'RB095' then null; end;
    perform pg_temp.rb_as('ann'); select count(*) into c0 from public.named_shares;   -- by the same owner: the person keeps the one share
    e := public.vendor_appraisal_share(s2, 'Old Rbolder', 'rb-older@example.com', 'Lawyer', '', 'RB second note');
    select * into r from public.named_shares where id = sh_old;
    if (e->>'share_id')::uuid <> sh_old or (select count(*) from public.named_shares) <> c0 or r.copies <> array[s1, s2] or r.expires_at <> ((now() at time zone 'Pacific/Auckland')::date + 31)::timestamp at time zone 'Pacific/Auckland'
       or (e->>'until')::date <> (now() at time zone 'Pacific/Auckland')::date + 30 or r.stopped_at is not null then bad := bad || 'shared again with a newer version: ' || to_jsonb(r)::text || '; '; end if;
    if not exists (select 1 from public.appraisal_events where id = (e->>'event_id')::bigint and kind = 'shared' and actor = 'rb-ann@example.com' and detail->>'version' = '2' and detail->>'by' = 'Ann') then bad := bad || 'Tim isn''t told it was shared again; '; end if;
    j := public.share_mail_take((e->'mail_ids'->>0)::uuid);
    if j->>'to' <> 'rb-older@example.com' or j->>'version' <> '2' or j->>'by' <> 'Ann' or j->>'note' <> 'RB second note' or (select to_email from public.appraisal_share_mail where id = (e->'mail_ids'->>1)::uuid) <> 'rb-ann@example.com' then bad := bad || 'the email when shared again: ' || coalesce(j::text, 'none') || '; '; end if;
    begin perform public.vendor_appraisal_share(s2, 'Old Rbolder', 'rb-older@example.com', 'Lawyer'); bad := bad || 'the same copy twice; '; exception when others then if sqlerrm !~ 'can already open this' then bad := bad || sqlerrm || '; '; end if; end;
    perform pg_temp.rb_as('older'); if public.vendor_appraisal_read(chain)->>'version' <> '2' or public.vendor_appraisal_read(chain, 1)->>'role' <> 'shared' then bad := bad || 'they can''t open both; '; end if;
    perform pg_temp.rb_as('ann'); if not exists (select 1 from jsonb_array_elements(public.vendor_appraisal_shares(s2)->'people') p where p->>'id' = sh_old::text and p->>'current' = 'true') then bad := bad || 'the list after sharing again; '; end if;
    -- its last day never moves alone, nor earlier
    begin update public.named_shares set expires_at = expires_at + interval '1 day' where id = sh_old; bad := bad || 'a share made longer by itself; '; exception when others then null; end;
    -- a second live share of the same person (one whose seller wasn't sent this copy): stopping either closes everything
    insert into public.named_shares (kind, subject_id, copies, property_id, person_name, person_email, person_as, shared_by_email, made_by, expires_at) values ('appraisal', chain, array[s1], pid, 'Old Rbolder', 'rb-older@example.com', 'Lawyer', 'rb-bob@example.com', 'rb-bob@example.com', now() + interval '9 days');
    perform public.appraisal_share_stop(sh_old);
    perform pg_temp.rb_as('older'); begin perform public.vendor_appraisal_read(chain); bad := bad || 'stopped, but another share still opened it; '; exception when others then null; end;
    raise exception using errcode = 'RB094';
  exception when sqlstate 'RB094' then null; end;
  if exists (select 1 from public.named_shares where person_email = 'rb-older@example.com') then bad := bad || 'the shared-again check left something; '; end if;
  out := out || 'shared again: the same share gets the newer version, 30 days from today; ';
  perform pg_temp.rb_as('ann');

  -- ── the agreements before the withdrawal: Bob signed one naming version 1; Ann hasn't signed hers, already sent and with her lawyer ──
  perform public.vendor_appraisal_proceed(s2);
  select id, appraisal into pl, e from public.prelistings where property_id = pid and contact_email = 'rb-ann@example.com';
  if e->>'price' is null then bad := bad || 'the fixture''s price; '; end if;
  perform public.vendor_appraisal_plan_save(s2, '{"sel":{"rb_item":1},"total":100}');
  perform pg_temp.rb_as('gus');
  insert into auth.users (id) values (md5('rb092ann')::uuid), (md5('rb092bob')::uuid);
  perma := 'https://packages.dunnerstunner.co.nz/onboarding/?appraisal=' || chain || '&v=';
  insert into public.agreements (address, property_id, status, config) values ('RB 22 Sharing Street, Rbvale', pid, 'draft', jsonb_build_object('appr', 'done', 'ask', '575000', 'apprUrl', perma || '1')) returning id into ag;
  insert into public.agreement_people (agreement_id, position, legal_name, email, user_id) values (ag, 1, 'Bob Rbshare', 'rb-bob@example.com', md5('rb092bob')::uuid);
  update public.agreements set status = 'sent' where id = ag; update public.agreement_people set signed_at = now() where agreement_id = ag; update public.agreements set status = 'signed', signed_at = now() where id = ag;
  insert into public.agreements (address, property_id, status, config) values ('RB 22 Sharing Street, Rbvale', pid, 'draft', jsonb_build_object('appr', 'done', 'ask', '575000', 'apprUrl', perma || '2')) returning id into ag2;
  insert into public.agreement_people (agreement_id, position, legal_name, email, user_id) values (ag2, 1, 'Ann Rbshare', 'rb-ann@example.com', md5('rb092ann')::uuid);
  update public.agreements set status = 'parked', sent_at = now() where id = ag2;
  insert into public.lawyer_links (agreement_id, lawyer_name, email, expires_at) values (ag2, 'Lou Rblaw', 'rb-lou@example.com', now() + interval '20 days');
  perform pg_temp.rb_as('ann'); execute 'set local role authenticated'; select count(*) into n from public.agreements where id = ag2; execute 'reset role'; if n <> 1 then bad := bad || 'the fixture''s agreement isn''t Ann''s to read; '; end if;
  if public.vendor_appraisal_shares(s2)->>'agreement_id' is distinct from ag2::text then bad := bad || 'the share screen doesn''t offer her agreement; '; end if;
  perform pg_temp.rb_as('gus');
  -- one Tim leaves out of the withdrawal, naming version 1, which Ann signs only afterwards; and a draft an earlier sign-in had already tied to her
  insert into public.agreements (address, property_id, status, config, answers, legal) values ('RB 22 Sharing Street, Rbvale', pid, 'draft', jsonb_build_object('appr', 'done', 'apprUrl', perma || '1'), full_an, '{"choice":"waive"}') returning id into ag4;
  insert into public.agreement_people (agreement_id, position, legal_name, email) values (ag4, 1, 'Ann Rbshare', 'rb-ann@example.com');
  insert into public.agreements (address, property_id, status, config) values ('RB 22 Sharing Street, Rbvale', pid, 'draft', jsonb_build_object('appr', 'done', 'ask', '575000', 'apprUrl', perma || '2')) returning id into ag5;
  insert into public.agreement_people (agreement_id, position, legal_name, email, user_id) values (ag5, 1, 'Ann Rbshare', 'rb-ann@example.com', md5('rb092ann')::uuid);
  -- claiming: never a draft; one that has gone out, yes
  perform pg_temp.rb_as('ann'); execute 'set local role authenticated'; perform public.claim_my_agreements(); select count(*) into n from public.agreements where id = ag4; execute 'reset role';
  if n <> 0 or (select user_id from public.agreement_people where agreement_id = ag4) is not null then bad := bad || 'a draft never sent was claimed; '; end if;
  update public.agreements set status = 'sent' where id = ag4;
  execute 'set local role authenticated'; select count(*) into n from public.claim_my_agreements() c where c = ag4; if n <> 1 or not exists (select 1 from public.agreements where id = ag4) then bad := bad || 'one sent isn''t claimed; '; end if; execute 'reset role';
  perform pg_temp.rb_as('gus');
  select to_jsonb(a)::text || (select to_jsonb(p)::text from public.agreement_people p where p.agreement_id = a.id) into cfg from public.agreements a where a.id = ag;

  if pg_temp.rb_probe('ann', chain, s2, 2, ph, sh_sam) !~ 'price=y' then bad := bad || 'the probe can''t see the figures before they go; '; end if;

  perform pg_temp.rb_as('gus');
  -- Questions before we meet that Tim made himself, with this appraisal's link and figures; and one with figures of another kind
  insert into public.prelistings (address, contact_name, contact_email, property_id, status, appraisal) values ('RB 22 Sharing Street, Rbvale', 'Bob Rbshare', 'rb-bob@example.com', pid, 'appraisal', jsonb_build_object('price', '$1 to $2', 'marketing', 'RB', 'note', 'RB kept', 'link', perma || '1')) returning id into plb;
  insert into public.prelistings (address, contact_name, contact_email, property_id, status, appraisal) values ('RB 22 Sharing Street, Rbvale', 'Bob Rbshare', 'rb-bob@example.com', pid, 'closed', '{"price":"RB other"}') returning id into plc;
  -- ── withdrawing ──
  begin perform public.agent_appraisal_withdraw(chain, 1, 'market', 'RB'); bad := bad || 'withdrew without seeing version 2; '; exception when others then null; end;
  begin perform public.agent_appraisal_withdraw(chain, 2, 'rubbish', 'RB'); bad := bad || 'no reason chosen; '; exception when others then null; end;
  begin perform public.agent_appraisal_withdraw(chain, 2, 'market', '  '); bad := bad || 'nothing to tell them; '; exception when others then null; end;
  begin perform public.agent_appraisal_withdraw(chain, 2, 'market', 'RB', '', array[ag]); bad := bad || 'took back a signed agreement; '; exception when others then if sqlerrm !~ 'has been signed' then bad := bad || sqlerrm || '; '; end if; end;
  if exists (select 1 from public.appraisal_withdrawals where chain_id = chain) then bad := bad || 'a refused withdrawal left something; '; end if;
  j := public.agent_appraisal_withdraw(chain, 2, 'market', 'RB the market has moved.', 'rbprivate reason', array[ag2, ag5]); wid := (j->>'withdrawal_id')::uuid;
  if (select string_agg(to_email, ',' order by to_email) from public.appraisal_share_mail where withdrawal_id = wid) is distinct from 'rb-ann@example.com,rb-bob@example.com,rb-kim@example.com,rb-sam@example.com' then bad := bad || 'who was told: ' || (select string_agg(to_email, ',' order by to_email) from public.appraisal_share_mail where withdrawal_id = wid) || '; '; end if;
  e := public.share_mail_take((j->'mail_ids'->>0)::uuid); if e->>'message' <> 'RB the market has moved.' or e::text like '%rbprivate%' then bad := bad || 'the withdrawal''s email; '; end if;
  begin perform public.agent_appraisal_withdraw(chain, 2, 'market', 'RB'); bad := bad || 'withdrawn twice; '; exception when others then null; end;
  begin update public.appraisal_withdrawals set message = 'x' where id = wid; bad := bad || 'a withdrawal was changed; '; exception when others then null; end;
  begin delete from public.appraisal_withdrawals where id = wid; bad := bad || 'a withdrawal was undone; '; exception when others then null; end;
  -- Ann signs, after the withdrawal, the agreement he left as it was: properly signed, every check still made, and it opens nothing (every cell below)
  perform pg_temp.rb_as('ann');
  for r in select * from (values ('{"guide":["0"],"acks":[]}'::jsonb, 'waive', 'each part'), (full_an - 'acks', 'waive', 'each part'), (full_an || '{"acks":["0"]}'::jsonb, 'waive', 'tick each item'), (full_an, '', 'Legal advice')) v(an, lg, want) loop
    begin
      update public.agreements set answers = r.an, legal = jsonb_build_object('choice', r.lg) where id = ag4;
      begin perform public.vendor_sign(ag4, 'agreements/' || ag4 || '/signatures/rb.png', '{"rb":1}', 'RB'); ask := 'signed'; exception when others then ask := sqlerrm; end;
      raise exception using errcode = 'RB095', message = ask;
    exception when sqlstate 'RB095' then if position(r.want in sqlerrm) = 0 then bad := bad || 'signing without ' || r.want || ': ' || sqlerrm || '; '; end if; end;
  end loop;
  execute 'set local role authenticated'; j := public.vendor_sign(ag4, 'agreements/' || ag4 || '/signatures/rb.png', '{"rb":1}', 'RB'); execute 'reset role';
  if (j->>'remaining')::int <> 0 or (select status from public.agreements where id = ag4) <> 'signed' or not exists (select 1 from public.signatures where agreement_id = ag4 and snapshot_sha256 = encode(extensions.digest('{"rb": 1}'::jsonb::text, 'sha256'), 'hex')) then bad := bad || 'signing as before: ' || j::text || '; '; end if;
  update public.agreement_people set signed_at = clock_timestamp() where agreement_id = ag4;   -- the whole block is one moment to now(), so the real time is put on it
  begin perform public.vendor_sign(ag4, 'x', '{"rb":1}', 'RB'); bad := bad || 'signed twice; '; exception when others then null; end;
  -- every cell again, for version 1 (which Bob's signed agreement names) and version 2
  for n in 1 .. 2 loop
    x := pg_temp.rb_probe('ann', chain, case n when 1 then s1 else s2 end, n, ph, sh_sam); if x <> a_wd then bad := bad || 'WITHDRAWN SELLER v' || n || ': ' || x || '; '; end if; k := k + 1;
    x := pg_temp.rb_probe('bob', chain, case n when 1 then s1 else s2 end, n, ph, sh_sam); if x <> (case n when 1 then a_sg else a_wd end) then bad := bad || 'WITHDRAWN SIGNED SELLER v' || n || ': ' || x || '; '; end if; k := k + 1;
    x := pg_temp.rb_probe('sam', chain, case n when 1 then s1 else s2 end, n, ph, sh_sam); if x <> a_wd then bad := bad || 'WITHDRAWN SHARED v' || n || ': ' || x || '; '; end if; k := k + 1;
    foreach x in array array['una', 'eve', 'fay', 'pat', 'zed'] loop if pg_temp.rb_probe(x, chain, case n when 1 then s1 else s2 end, n, ph, sh_sam) <> a_no then bad := bad || 'WITHDRAWN ' || x || ' v' || n || ': ' || pg_temp.rb_probe(x, chain, s1, 1, ph, sh_sam) || '; '; end if; k := k + 1; end loop;
  end loop;
  x := pg_temp.rb_probe('kim', chain, s1, 1, ph, sh_sam); if x <> a_wd then bad := bad || 'WITHDRAWN KIM: ' || x || '; '; end if; k := k + 1;
  perform pg_temp.rb_as('bob'); if public.vendor_appraisal_read(chain)->>'signed_version' is distinct from '1' then bad := bad || 'Bob''s notice names his agreement''s version; '; end if;
  -- someone Bob shares with has nothing after it, even though Bob himself still opens it (a share made straight in the table, as the page can't)
  insert into public.named_shares (kind, subject_id, copies, property_id, person_name, person_email, person_as, shared_by_email, shared_by_name, made_by, expires_at) values ('appraisal', chain, array[s1], pid, 'Jan Rbjan', 'rb-jan@example.com', 'Lawyer', 'rb-bob@example.com', 'Bob', 'rb-bob@example.com', now() + interval '9 days');
  x := pg_temp.rb_probe('jan', chain, s1, 1, ph, sh_sam); if x <> a_wd then bad := bad || 'SHARED BY THE SIGNED SELLER: ' || x || '; '; end if; k := k + 1;
  -- the exception fails closed: free text, another form of the link, not yet given, not signed by them
  perform pg_temp.rb_as('bob');
  for r in select * from (values ('{"appr":"pending"}'), ('{"apprUrl":"See the appraisal"}'), ('{"apprUrl":"' || replace(perma, 'https', 'http') || '1"}'), ('{"apprUrl":"' || replace(perma, '&v=', '') || '"}')) v(c) loop
    begin
      insert into public.agreements (address, property_id, status, config) values ('RB 22 Sharing Street, Rbvale', pid, 'draft', '{"appr":"done"}') returning id into ag3;
      alter table public.agreements disable trigger agreements_appr_link; alter table public.agreements disable trigger guard_signed_agreement;
      update public.agreements set config = jsonb_build_object('appr', 'done', 'apprUrl', perma || '2') || r.c::jsonb, status = 'signed' where id = ag3;
      insert into public.agreement_people (agreement_id, position, legal_name, email, signed_at) values (ag3, 1, 'Bob Rbshare', 'rb-bob@example.com', now());
      begin j := public.vendor_appraisal_read(chain, 2); if j->>'withdrawn' is distinct from 'true' then x := 'open'; else x := 'closed'; end if; exception when others then x := 'closed'; end;
      raise exception using errcode = 'RB093', message = x;
    exception when sqlstate 'RB093' then if sqlerrm <> 'closed' then bad := bad || 'the exception opened for ' || r.c || '; '; end if; end;
  end loop;
  -- the agreements: the unsigned one back to a draft, out of Ann's sight, its lawyer link closed, the link off it; the signed one untouched
  perform pg_temp.rb_as('gus');
  if not exists (select 1 from public.agreements a where a.id = ag2 and a.status = 'draft' and not a.config ? 'apprUrl' and a.config->>'ask' = '575000') or exists (select 1 from public.lawyer_links where agreement_id = ag2 and expires_at > now())
     or not exists (select 1 from public.agreement_events where agreement_id = ag2 and kind = 'taken_back') then bad := bad || 'the draft agreement taken back; '; end if;
  if (select to_jsonb(a)::text || (select to_jsonb(p)::text from public.agreement_people p where p.agreement_id = a.id) from public.agreements a where a.id = ag) is distinct from cfg then bad := bad || 'the signed agreement changed; '; end if;
  begin update public.agreements set config = config || jsonb_build_object('apprUrl', perma || '2') where id = ag2; bad := bad || 'a withdrawn version''s link went on an agreement; '; exception when others then null; end;
  -- closed to Ann by every route: she signs in again (which claims), then asks the tables and the functions directly
  perform pg_temp.rb_as('ann'); execute 'set local role authenticated';
  if exists (select 1 from public.claim_my_agreements() c where c in (ag2, ag5)) then bad := bad || 'the agreement taken back was claimed again; '; end if;
  select (select count(*) from public.agreements where id in (ag2, ag5)) + (select count(*) from public.agreement_people where agreement_id in (ag2, ag5)) + (select count(*) from public.lawyer_links where agreement_id in (ag2, ag5)) into n;
  if n <> 0 or public.is_party(ag2) or public.is_party(ag5) then bad := bad || 'Ann still reads the agreement taken back (' || n || ' rows); '; end if;
  execute 'reset role';
  for r in select * from (values ('select public.vendor_sign($1, ''x'', ''{}'', ''RB'')::text'), ('select public.vendor_send_to_lawyer($1, ''Lou'', '''', ''rb-lou@example.com'')::text'), ('select public.require_open($1)::text')) v(s) loop
    begin execute r.s using ag2; bad := bad || 'Ann could still: ' || r.s || '; '; exception when others then if sqlerrm <> 'Not your agreement' then bad := bad || r.s || ': ' || sqlerrm || '; '; end if; end;
  end loop;
  -- sent again, she claims it and reads it as any other
  perform pg_temp.rb_as('gus'); update public.agreements set status = 'sent' where id = ag2;
  perform pg_temp.rb_as('ann'); execute 'set local role authenticated';
  select count(*) into n from public.claim_my_agreements() c where c = ag2;
  if n <> 1 or not exists (select 1 from public.agreements where id = ag2) then bad := bad || 'sent again, but she can''t claim it; '; end if;
  execute 'reset role';
  -- in person, on Tim's device: a draft is signed as before, each check still made
  perform pg_temp.rb_as('gus');
  insert into public.agreements (address, property_id, status, config, answers, legal) values ('RB 22 Sharing Street, Rbvale', pid, 'draft', '{"appr":"done"}', '{}', '{"choice":"waive"}') returning id into ag6;
  insert into public.agreement_people (agreement_id, position, legal_name, email) values (ag6, 1, 'Bob Rbshare', 'rb-bob@example.com') returning id into sh_old;
  begin perform public.agent_sign_in_person(ag6, sh_old, 'agreements/' || ag6 || '/signatures/rb.png', '{"rb":1}', 'RB'); bad := bad || 'signed in person with nothing read; '; exception when others then if sqlerrm !~ 'plain-English guide' then bad := bad || sqlerrm || '; '; end if; end;
  update public.agreements set answers = full_an where id = ag6;
  -- (029's guard on every signature: in person, the ID Tim checked is kept in the signed record)
  j := public.agent_sign_in_person(ag6, sh_old, 'agreements/' || ag6 || '/signatures/rb.png', jsonb_build_object('rb', 1, 'id_check', jsonb_build_object('type', 'passport', 'checked', true, 'by', 'RB Agent', 'at', now())), 'RB');
  if (j->>'remaining')::int <> 0 or (select status from public.agreements where id = ag6) <> 'signed' then bad := bad || 'signing in person as before: ' || j::text || '; '; end if;
  if not exists (select 1 from public.appraisal_withdrawals w where w.id = wid and exists (select 1 from jsonb_array_elements(w.held) h where h->'appraisal'->>'price' is not null and h->>'prelisting_id' = pl::text) and exists (select 1 from jsonb_array_elements(w.held) h where h->'appraisal'->>'price' = '$1 to $2' and h->>'prelisting_id' = plb::text)) then bad := bad || 'the held figures; '; end if;
  if (select appraisal - 'link' from public.prelistings where id = plb) is distinct from '{"note":"RB kept","withdrawn":true}'::jsonb or (select appraisal->>'price' from public.prelistings where id = plc) is distinct from 'RB other' then bad := bad || 'the figures Tim put in Questions before we meet; '; end if;
  -- Tim keeps the sealed copy, and its fingerprint still matches
  perform pg_temp.rb_as('gus'); if not (public.agent_appraisal_seal_check(s1)->>'ok')::boolean or not (public.agent_appraisal_seal_check(s2)->>'ok')::boolean then bad := bad || 'a withdrawn copy''s seal; '; end if;
  begin perform public.agent_appraisal_share(s2, 'rb-ann@example.com', 'Xi Rb', 'rb-x@example.com', 'Family'); bad := bad || 'Tim shared a withdrawn copy; '; exception when others then null; end;
  out := out || 'withdrawn: closed to everyone but the seller whose signed agreement names it, 4 told, the signed agreement untouched; ';

  -- ── version 3 after it opens normally, and the earlier two stay closed ──
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) select property_id, 'RB v3', address, 'draft', setup, fields, sections from public.appraisal_views where id = v1 returning id into v3;
  insert into public.appraisal_versions (appraisal_id, previous_id, chain_id, made_by) values (v3, v2, chain, 'rb-gus@example.com');
  -- someone two owners share with, both ticked: the new copy goes on both shares, with one email
  begin
    insert into public.named_shares (kind, subject_id, copies, property_id, person_name, person_email, person_as, shared_by_email, shared_by_name, made_by, expires_at)
      select 'appraisal', q.subject_id, q.copies, q.property_id, q.person_name, q.person_email, q.person_as, 'rb-bob@example.com', 'Bob', 'rb-bob@example.com', now() + interval '9 days' from public.named_shares q where q.id = sh_sam returning id into sh_old;
    j := public.agent_appraisal_send(v3, array['rb-ann@example.com', 'rb-bob@example.com'], 'Updated: RB', mail, jsonb_build_object('shares', jsonb_build_array(sh_old, sh_sam)));
    if jsonb_array_length(j->'share_mail_ids') <> 1 or (select count(*) from public.named_shares q where q.id in (sh_sam, sh_old) and (j->>'snapshot_id')::uuid = any (q.copies)) <> 2 then bad := bad || 'two owners'' shares of one person, sent an update: ' || j::text || '; '; end if;
    -- the email says the same day and name as the page they open
    select to_jsonb(q) into e from public.named_shares q where q.id = public.appraisal_share_of((j->>'snapshot_id')::uuid, (select person_email from public.named_shares where id = sh_sam));
    j := public.share_mail_take((j->'share_mail_ids'->>0)::uuid);
    if (e->>'id')::uuid = sh_old or j->>'by' is distinct from e->>'shared_by_name' or (j->>'until')::date is distinct from public.share_until((e->>'expires_at')::timestamptz) then bad := bad || 'the update''s email names another share: ' || coalesce(j::text, 'none') || '; '; end if;
    raise exception using errcode = 'RB096';
  exception when sqlstate 'RB096' then null; end;
  j := public.agent_appraisal_send(v3, array['rb-ann@example.com', 'rb-bob@example.com'], 'Updated: RB', mail, jsonb_build_object('shares', jsonb_build_array(sh_sam))); s3 := (j->>'snapshot_id')::uuid;
  x := pg_temp.rb_probe('ann', chain, s3, 3, ph, sh_sam); if x <> a_s then bad := bad || 'VERSION 3 SELLER: ' || x || '; '; end if; k := k + 1;
  x := pg_temp.rb_probe('sam', chain, s3, 3, ph, sh_sam); if x <> a_sh then bad := bad || 'VERSION 3 SHARED: ' || x || '; '; end if; k := k + 1;
  perform pg_temp.rb_as('ann'); j := public.vendor_appraisal_read(chain, 2); if j->>'withdrawn' <> 'true' or j->'newest'->>'version' <> '3' then bad := bad || 'version 2 after version 3; '; end if;
  if public.vendor_appraisal_read(chain)->'earlier' <> '[]' then bad := bad || 'a withdrawn version is listed as an earlier one; '; end if;
  -- Kim holds only a withdrawn version: said so, and given version 3 on the same share
  perform pg_temp.rb_as('gus');
  if public.agent_appraisal_shares_open(chain)->sh_pat::text is distinct from 'null'::jsonb then bad := bad || 'Tim''s list says Kim can open something; '; end if;
  e := public.agent_appraisal_share(s3, 'rb-ann@example.com', 'Kim Rbkept', 'rb-kim@example.com', 'Family');
  if (e->>'share_id')::uuid <> sh_pat or (select copies from public.named_shares where id = sh_pat) <> array[s1, s3] or (public.share_mail_take((e->'mail_ids'->>1)::uuid)->>'by_tim')::boolean is distinct from true then bad := bad || 'Kim given version 3; '; end if;
  x := pg_temp.rb_probe('kim', chain, s3, 3, ph, sh_sam); if x <> a_sh then bad := bad || 'VERSION 3 KIM: ' || x || '; '; end if; k := k + 1;
  out := out || 'version 3 opens normally, for one who held a withdrawn version too; ';

  if (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_snapshots q where q.id = any (snap_ids)) <> snaps then bad := bad || 'a sealed copy already there changed; '; end if;
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) <> guard then bad := bad || 'the signing guard changed; '; end if;
  perform pg_temp.rb_as('');
  raise exception 'ROLLBACK %', case when bad = '' then 'all checks passed' else 'PROBLEMS: ' || bad end || ' | ' || k || ' people asked everything; ' || out;
end $t$;
