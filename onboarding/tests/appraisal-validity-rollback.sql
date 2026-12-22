-- Rollback test for migration 074 (an appraisal valid until the date Tim sets when he sends it, six weeks unless he chooses another). Run
-- with onboarding/tests/appraisal-validity-rollback.js, which puts the whole migration inside the block, so one statement applies it,
-- runs the checks and then raises, which undoes it all. Nothing is kept: no function, no row.
-- The output is ONE line, the exception message: "all checks passed | ..." or "PROBLEMS: n | ...". Lower case reads as expected;
-- CAPITALS or "false" mean something was wrong.
-- Needs 066 and 070 applied (on live they are; on the local stand-in, the chain to 070: tests/appraisal-validity-rollback.js says how).
-- Written to run as the practice run on LIVE (once Tim says "ready", by the thread, never the builder) as well as on the local stand-in.
-- It only reads what is already there (to show nothing stored changes) and writes invented rows of its own inside the block (addresses
-- "RB ... Valid Street, Rbvale", emails at example.com), all undone by the final raise. Nothing is emailed: the emails are the notify
-- function's, which this block never calls. It prints counts, dates of its own rows and true/false only, never a real row's.
-- The copies that must already be old can't be waited for, and a stored copy never changes, so they are inserted with their sealing and
-- their date in the past, each with its true fingerprint (appraisal_seal_of).
do $t$
declare out text := ''; x text; ok boolean; j jsonb; e jsonb; n int; r record; tz text; ds text; was jsonb := jsonb_build_object(
    'agent_appraisal_send', '3662265d36ab22936a7cec04e9f01601', 'vendor_appraisal_read', '0e02fdc02b9d1b792532978ce931823e', 'vendor_appraisal_ask_update', '86824c1707251767fbb33b2f9920757d',
    'agent_appraisal_seal_check', '84f7e79afc2c74fd80a9922c67a24987', 'appraisal_expires_at', 'c9a6e38e037eca4b773fe64ad5720c86');
  four text[] := array['agent_appraisal_send', 'vendor_appraisal_read', 'vendor_appraisal_ask_update', 'agent_appraisal_seal_check'];
  others_before text; trg_before text; pol_before text; snaps_before text; views_before text; acl_before text; snap_ids uuid[]; view_ids uuid[]; old_row text; guard_before text;
  nzd date := (now() at time zone 'Pacific/Auckland')::date; d date; pid uuid; a_old uuid; a1 uuid; a2 uuid; b1 uuid; b2 uuid; c1 uuid; e1 uuid; s_old uuid; s1 uuid; s2 uuid; sb1 uuid; sb2 uuid; sc uuid; se uuid;
  t_old timestamptz := now() - interval '3 months 2 days'; t_new timestamptz := now() - interval '50 days'; cont jsonb; mb int; sb int; eb int;
  agent text := '{"sub":"00000000-0000-4000-8000-0000000000e7","email":"rb-valid-agent@example.com","role":"authenticated"}';
  owner text := '{"sub":"00000000-0000-4000-8000-0000000000e8","email":"rb-valid-owner@example.com","role":"authenticated"}';
  rcp jsonb := '[{"email":"rb-valid-owner@example.com","name":"Robin Rbvalid"}]'; who text := 'rb-valid-agent@example.com';
  mail text := E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim'; subj text := 'Your appraisal: RB';
begin
  -- the signing guard and the functions 074 was written from must be exactly the ones expected before anything else runs: stop at once if not
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  end if;
  for r in select key, value from jsonb_each_text(was) loop
    select md5(pg_get_functiondef(p.oid)) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = r.key;
    if x is distinct from r.value then raise exception 'STOPPED: % here is not the one 074 was written from (md5 %), so nothing was run', r.key, coalesce(x, 'none'); end if;
  end loop;
  if exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and proname = 'appraisal_ends_at') then raise exception 'STOPPED: 074 is already applied here'; end if;

  -- ── before 074: a copy really sent and sealed by the function as it was (no valid until) ──
  insert into public.agents (email, name) values (who, 'RB Agent');
  insert into public.properties (address) values ('RB 5 Valid Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role, source) values (pid, 1, 'Robin Rbvalid', 'Robin', 'rb-valid-owner@example.com', 'owner', 'agreement');
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values
    (pid, 'RB old', 'RB 5 Valid Street, Rbvale', 'draft', '{"v":1}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"para","text":"RB words."}]') returning id into a_old;
  perform set_config('request.jwt.claims', agent, true);
  s_old := (public.agent_appraisal_send(a_old, array['rb-valid-owner@example.com'], subj, mail, '{"validUntil":"2099-01-01"}')->>'snapshot_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  select to_jsonb(s)::text into old_row from public.appraisal_snapshots s where id = s_old;
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (four);
  select string_agg(p.proname || ':' || coalesce(p.proacl::text, '') || ':' || p.proowner || ':' || p.prosecdef || ':' || p.provolatile::text || ':' || coalesce(p.proconfig::text, ''), ',' order by p.proname) into acl_before
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (four);
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || tgenabled::text || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')), coalesce(array_agg(q.id), '{}') into snaps_before, snap_ids from public.appraisal_snapshots q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')), coalesce(array_agg(q.id), '{}') into views_before, view_ids from public.appraisal_views q;

  $mig$__MIGRATION__$mig$;

  -- ── applying 074: four functions and one new one, nothing else ──
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (four) and p.proname <> 'appraisal_ends_at';
  out := out || case when x = others_before then 'no other function changed' else 'ANOTHER FUNCTION CHANGED' end || '; ';
  select string_agg(p.proname || ':' || coalesce(p.proacl::text, '') || ':' || p.proowner || ':' || p.prosecdef || ':' || p.provolatile::text || ':' || coalesce(p.proconfig::text, ''), ',' order by p.proname) into x
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (four);
  out := out || 'the four keep their signatures, grants, owner, security definer and search_path: ' || (x = acl_before) || '; ';
  out := out || 'the new one is callable by nobody: ' || (not has_function_privilege('anon', 'public.appraisal_ends_at(timestamptz, jsonb)', 'execute') and not has_function_privilege('authenticated', 'public.appraisal_ends_at(timestamptz, jsonb)', 'execute')
    and (select proconfig::text = '{search_path=public}' and not prosecdef from pg_proc where oid = 'public.appraisal_ends_at(timestamptz, jsonb)'::regprocedure)) || '; ';
  select string_agg(p.proname, ',' order by p.proname) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosrc ~ 'appraisal_expires_at';
  out := out || 'three months is read in one place: ' || (x = 'appraisal_ends_at') || '; ';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || tgenabled::text || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal;
  out := out || case when x = trg_before then 'every trigger unchanged' else 'A TRIGGER CHANGED' end || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into x from pg_policies q;
  out := out || case when x = pol_before then 'no policy changed' else 'A POLICY CHANGED' end || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.appraisal_snapshots q;
  out := out || case when x = snaps_before then 'no sealed copy changed' else 'A SEALED COPY CHANGED' end || '; ';
  -- every copy already there still gives its own fingerprint (counted only; an invented stand-in row may hold a made-up one)
  select count(*) filter (where q.seal_sha256 = public.appraisal_seal_of(q.version, q.sealed_at, q.content, q.files, q.recipients, q.sent_by)), count(*) into n, mb from public.appraisal_snapshots q where q.id = any (snap_ids) and q.seal_sha256 !~ '^(.)\1+$';
  out := out || 'every copy already there still matches its fingerprint: ' || (n = mb) || ' (' || n || ' of ' || mb || '); ';

  -- ── the rule: when a copy goes out of date ──
  x := '';
  foreach tz in array array['UTC', 'Pacific/Auckland', 'America/Los_Angeles'] loop
    foreach ds in array array['ISO, MDY', 'German, DMY'] loop
      perform set_config('TimeZone', tz, true); perform set_config('DateStyle', ds, true);
      for r in select * from (values
          -- summer: midnight NZDT is 11:00 UTC; winter: midnight NZST is 12:00 UTC
          ('2027-02-03', '2027-02-03 11:00:00+00'), ('2027-07-10', '2027-07-10 12:00:00+00'), ('2026-12-31', '2026-12-31 11:00:00+00'), ('2028-02-28', '2028-02-28 11:00:00+00'), ('2028-02-29', '2028-02-29 11:00:00+00'),
          -- the weekends the clocks change (4 April and 26 September 2027)
          ('2027-04-03', '2027-04-03 11:00:00+00'), ('2027-04-04', '2027-04-04 12:00:00+00'), ('2027-09-25', '2027-09-25 12:00:00+00'), ('2027-09-26', '2027-09-26 11:00:00+00')) v(day, ends) loop
        if public.appraisal_ends_at('2026-12-23 00:00:00+00', jsonb_build_object('valid_until', r.day)) is distinct from r.ends::timestamptz then x := x || tz || ':' || r.day || ' '; end if;
      end loop;
      -- no valid until: three months exactly, clamped, as before
      for r in select * from (values ('2026-11-29T03:00:00Z', '2027-02-28T03:00:00Z'), ('2026-11-30T23:30:00Z', '2027-02-28T23:30:00Z'), ('2026-08-31T03:00:00Z', '2026-11-30T03:00:00Z'), ('2027-11-30T03:00:00Z', '2028-02-29T03:00:00Z'), ('2026-12-01T03:00:00Z', '2027-03-01T03:00:00Z')) v(a, b) loop
        if public.appraisal_ends_at(r.a::timestamptz, '{"v":1}') is distinct from r.b::timestamptz or public.appraisal_ends_at(r.a::timestamptz, null) is distinct from public.appraisal_expires_at(r.a::timestamptz) then x := x || tz || ':old ' || r.a || ' '; end if;
      end loop;
    end loop;
  end loop;
  perform set_config('TimeZone', 'UTC', true); perform set_config('DateStyle', 'ISO, MDY', true);
  out := out || case when x = '' then 'ends at midnight in new zealand after its last day, summer, winter and both clock changes; without one, three months as before; in any session' else 'THE RULE IS WRONG: ' || x end || '; ';

  -- ── the copy sent before 074 ──
  out := out || 'the old copy: the same row, no valid until: ' || ((select to_jsonb(s)::text = old_row and not (s.content ? 'valid_until') from public.appraisal_snapshots s where id = s_old)) || '; ';
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_seal_check(s_old);
  out := out || 'its fingerprint still matches, three months: ' || ((j->>'ok')::boolean and j->>'stored' = j->>'computed' and (j->>'expires_at')::timestamptz = public.appraisal_expires_at(now())) || '; ';

  -- ── sending: what is refused, in plain words, with nothing sent ──
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values
    (pid, 'RB valid', 'RB 5 Valid Street, Rbvale', 'draft', '{"v":1,"valid_until":"2099-01-01","validUntil":"2099-01-01"}',
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000,"valid_until":"2099-01-01"}],"valid_until":"2099-01-01"}',
     '[{"type":"para","text":"RB words.","valid_until":"2099-01-01"},{"type":"valid_until","text":"2099-01-01"}]') returning id into a1;
  select count(*) into sb from public.appraisal_snapshots; select count(*) into mb from public.appraisal_mail; select count(*) into eb from public.appraisal_events; x := ''; n := 0;
  for r in select * from (values ('null', 'Choose the date'), ('""', 'Choose the date'), ('42', 'Choose the date'), ('true', 'Choose the date'), ('{}', 'Choose the date'), ('["2027-02-03"]', 'Choose the date'), ('"six weeks"', 'Choose the date'),
      ('"2027-02-30"', 'Choose the date'), ('"2027-13-01"', 'Choose the date'), ('"2027-2-3"', 'Choose the date'), ('"03/02/2027"', 'Choose the date'), ('"infinity"', 'Choose the date'), ('"tomorrow"', 'Choose the date'), ('"2027-02-03T00:00:00Z"', 'Choose the date'),
      ('" ' || (nzd + 42) || '"', 'Choose the date'), ('"' || nzd || '"', 'has to be after today'), ('"' || (nzd - 1) || '"', 'has to be after today'), ('"1999-01-01"', 'has to be after today'),
      ('"' || ((nzd + interval '12 months')::date + 1) || '"', 'at most 12 months away'), ('"9999-12-31"', 'at most 12 months away')) v(val, says) loop
    n := n + 1;
    begin perform public.agent_appraisal_send(a1, array['rb-valid-owner@example.com'], subj, mail, jsonb_build_object('validUntil', r.val::jsonb)); x := x || 'sent ' || r.val || ' ';
    exception when others then if position(r.says in sqlerrm) = 0 then x := x || r.val || ' said ' || sqlerrm || ' '; end if; end;
  end loop;
  out := out || case when x = '' then n || ' wrong dates refused in plain words' else 'A WRONG DATE: ' || x end || '; ';
  out := out || 'nothing was sent: ' || ((select status from public.appraisal_views where id = a1) = 'draft' and (select count(*) from public.appraisal_snapshots) = sb and (select count(*) from public.appraisal_mail) = mb and (select count(*) from public.appraisal_events) = eb) || '; ';
  -- ── what is accepted (each undone at once, so the same appraisal is sent again) ──
  x := '';
  for r in select * from (values ('tomorrow', jsonb_build_object('validUntil', nzd + 1), nzd + 1), ('twelve months', jsonb_build_object('validUntil', (nzd + interval '12 months')::date), (nzd + interval '12 months')::date), ('four weeks', jsonb_build_object('validUntil', nzd + 28), nzd + 28),
      ('none', null::jsonb, nzd + 42), ('empty', '{}'::jsonb, nzd + 42), ('other extras only', '{"subject":{},"stdDocs":{}}'::jsonb, nzd + 42), ('not an object', '["validUntil"]'::jsonb, nzd + 42), ('the sealed name in the extras', '{"valid_until":"2099-01-01","content":{"valid_until":"2099-01-01"}}'::jsonb, nzd + 42)) v(nm, ex, want) loop
    cont := null;
    begin
      j := public.agent_appraisal_send(a1, array['rb-valid-owner@example.com'], subj, mail, r.ex);
      select content into cont from public.appraisal_snapshots where id = (j->>'snapshot_id')::uuid;
      raise exception 'UNDO';
    exception when others then if sqlerrm <> 'UNDO' then x := x || r.nm || ' refused: ' || sqlerrm || ' '; end if; end;
    if cont->>'valid_until' is distinct from r.want::text or position('2099' in cont::text) > 0 then x := x || r.nm || ' sealed ' || coalesce(cont->>'valid_until', 'none') || ' '; end if;
  end loop;
  out := out || case when x = '' then 'the date sent is the date sealed; none sent gives six weeks from today in new zealand; no other route sets it' else 'THE DATE SEALED IS WRONG: ' || x end || '; ';

  -- ── a dated copy, really sent: sealed, checked, read, and the ask refused while it is current ──
  s1 := (public.agent_appraisal_send(a1, array['rb-valid-owner@example.com'], subj, mail, jsonb_build_object('validUntil', nzd + 100))->>'snapshot_id')::uuid;
  j := public.agent_appraisal_seal_check(s1);
  out := out || 'a dated copy: its seal matches and covers the date, and its end is the date''s: ' || ((j->>'ok')::boolean and (j->>'seal_text')::jsonb->'content'->>'valid_until' = (nzd + 100)::text
    and encode(sha256(convert_to(j->>'seal_text', 'UTF8')), 'hex') = j->>'stored' and (j->>'expires_at')::timestamptz = (nzd + 101)::timestamp at time zone 'Pacific/Auckland') || '; ';
  begin update public.appraisal_snapshots set content = jsonb_set(content, '{valid_until}', '"2099-01-01"') where id = s1; out := out || 'A SEALED DATE CHANGED; '; exception when others then out := out || 'the sealed date never changes; '; end;
  -- an update starts fresh: six weeks again, not the 100 days
  a2 := (public.agent_appraisal_new_version(a1)->>'appraisal_id')::uuid;
  s2 := (public.agent_appraisal_send(a2, array['rb-valid-owner@example.com'], subj, mail, '{}')->>'snapshot_id')::uuid;
  out := out || 'an update starts fresh at six weeks: ' || ((select content->>'valid_until' = (nzd + 42)::text and version = 2 from public.appraisal_snapshots where id = s2)) || '; ';
  perform set_config('request.jwt.claims', owner, true);
  j := public.vendor_appraisal_read(a1, 1);
  out := out || 'the read gives each its own end: ' || (j->'content'->>'valid_until' = (nzd + 100)::text and (j->>'expires_at')::timestamptz = (nzd + 101)::timestamp at time zone 'Pacific/Auckland' and (j->'newest'->>'expires_at')::timestamptz = (nzd + 43)::timestamp at time zone 'Pacific/Auckland') || '; ';
  begin perform public.vendor_appraisal_ask_update(s2); out := out || 'ASKED WHILE CURRENT; '; exception when others then out := out || 'the ask on a current copy: ' || lower(sqlerrm) || '; '; end;

  -- ── copies already out of date: sealed in the past ──
  perform set_config('request.jwt.claims', '', true);
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values (pid, 'RB b1', 'RB 5 Valid Street, Rbvale', 'draft', '{}', '{}', '[]') returning id into b1;
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values (pid, 'RB b2', 'RB 5 Valid Street, Rbvale', 'draft', '{}', '{}', '[]') returning id into b2;
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values (pid, 'RB c1', 'RB 5 Valid Street, Rbvale', 'draft', '{}', '{}', '[]') returning id into c1;
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values (pid, 'RB e1', 'RB 5 Valid Street, Rbvale', 'draft', '{}', '{}', '[]') returning id into e1;
  -- b: version 1 without a date, over three months old; version 2 dated, its last day today (so still current)
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, recipients, sent_by, sent_at, sealed_at, seal_sha256) values
    (b1, b1, pid, 1, '{"address":"RB 5 Valid Street, Rbvale"}', rcp, who, t_old, t_old, public.appraisal_seal_of(1, t_old, '{"address":"RB 5 Valid Street, Rbvale"}', '[]', rcp, who)) returning id into sb1;
  cont := jsonb_build_object('address', 'RB 5 Valid Street, Rbvale', 'valid_until', nzd::text);
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, recipients, sent_by, sent_at, sealed_at, seal_sha256) values
    (b2, b1, pid, 2, cont, rcp, who, t_new, t_new, public.appraisal_seal_of(2, t_new, cont, '[]', rcp, who)) returning id into sb2;
  -- c: dated, its last day yesterday, though sealed less than three months ago
  cont := jsonb_build_object('address', 'RB 5 Valid Street, Rbvale', 'valid_until', (nzd - 1)::text);
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, recipients, sent_by, sent_at, sealed_at, seal_sha256) values
    (c1, c1, pid, 1, cont, rcp, who, t_new, t_new, public.appraisal_seal_of(1, t_new, cont, '[]', rcp, who)) returning id into sc;
  -- e: dated a year out, sealed over three months ago: still current
  cont := jsonb_build_object('address', 'RB 5 Valid Street, Rbvale', 'valid_until', (nzd + 200)::text);
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, recipients, sent_by, sent_at, sealed_at, seal_sha256) values
    (e1, e1, pid, 1, cont, rcp, who, t_old, t_old, public.appraisal_seal_of(1, t_old, cont, '[]', rcp, who)) returning id into se;
  perform set_config('request.jwt.claims', owner, true);
  begin perform public.vendor_appraisal_ask_update(sb2); out := out || 'ASKED ON ITS LAST DAY; '; exception when others then out := out || 'on its last day: ' || lower(sqlerrm) || '; '; end;
  begin perform public.vendor_appraisal_ask_update(sb1); out := out || 'ASKED WITH A CURRENT NEWER VERSION; '; exception when others then out := out || 'an old copy past three months, a newer one on its last day: ' || lower(sqlerrm) || '; '; end;
  begin perform public.vendor_appraisal_ask_update(se); out := out || 'ASKED BEFORE ITS DATE; '; exception when others then out := out || 'past three months but before its date: ' || lower(sqlerrm) || '; '; end;
  j := public.vendor_appraisal_read(c1);
  out := out || 'the day after its last: out of date from midnight, still readable: ' || ((j->>'expires_at')::timestamptz = nzd::timestamp at time zone 'Pacific/Auckland' and (j->>'expires_at')::timestamptz <= now() and j->'content'->>'address' is not null and not (j->>'asked')::boolean) || '; ';
  j := public.vendor_appraisal_ask_update(sc); e := public.vendor_appraisal_ask_update(sc);
  out := out || 'the ask then goes, once: ' || (j->>'event_id' is not null and e->>'event_id' is null and (e->>'asked')::boolean and (select kind = 'update_asked' and actor = 'rb-valid-owner@example.com' and notified_at is null from public.appraisal_events where id = (j->>'event_id')::bigint)) || '; ';
  perform set_config('request.jwt.claims', agent, true);
  out := out || 'the invented past copies'' seals match, old and dated: ' || ((public.agent_appraisal_seal_check(sb1)->>'ok')::boolean and (public.agent_appraisal_seal_check(sc)->>'ok')::boolean) || '; ';
  perform set_config('request.jwt.claims', '', true);

  out := out || 'the copies and appraisals already there still untouched: ' || ((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_snapshots q where q.id = any (snap_ids)) = snaps_before
    and (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_views q where q.id = any (view_ids)) = views_before) || '; ';
  out := out || 'signing guard 760e3d102c39745128881f89f0bf8534 unchanged: ' || (md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before) || '.';

  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' then 'PROBLEMS: ' || (select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g')) else 'all checks passed' end || ' | ' || out;
  raise exception 'ROLLBACK %', out;
end $t$;
