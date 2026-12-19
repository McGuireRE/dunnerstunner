-- Rollback test for migration 070 (every visit to a sent appraisal recorded: one 'opened' row per person per appraisal per hour). Run
-- with onboarding/tests/appraisal-visits-rollback.js, which puts the whole migration inside the block, so one statement applies it,
-- runs the checks and then raises, which undoes it all. Nothing is kept: no index swap, no function, no row.
-- The output is ONE line, the exception message: "all checks passed | ..." or "PROBLEMS: n | ...". Lower case reads as expected;
-- CAPITALS or "false" mean something was wrong.
-- Needs 037 applied (on live it is; on the local stand-in: tests/appraisal-send-standin.sql's chain, then 037 itself).
-- Written to run as the practice run on LIVE (once Tim says "ready", by the thread, never the builder) as well as on the local stand-in.
-- It only reads what is already there (to show nothing stored changes) and writes invented rows of its own inside the block (addresses
-- "RB ... Visit Street, Rbvale", emails at example.com), all undone by the final raise. Nothing is emailed: the emails are the notify
-- function's, which this block never calls.
-- "An hour later" can't be waited for inside one transaction (now() stands still), so a second invented appraisal is given an earlier
-- visit inserted directly with its time set back (61 minutes, and 59 minutes on a third), exactly the row a read an hour before makes.
do $t$
declare out text := ''; v_x text; ok boolean; j jsonb; e1 bigint; e2 bigint; e3 bigint; e4 bigint; e5 bigint; e6 bigint; e7 bigint; e8 bigint;
  old_body text; old_len int; old_acl text; old_cfg text; guard_before text; others_before text; trg_before text; pol_before text; ev_before text; ev_ids bigint[];
  pid uuid; a1 uuid; a2 uuid; b1 uuid; c1 uuid; s1 uuid; s2 uuid; sb uuid; sc uuid; n0 int; made int;
  owner text := json_build_object('email', 'rb-visit-owner@example.com', 'sub', '33333333-3333-3333-3333-333333333370', 'role', 'authenticated')::text;
  owner_caps text := json_build_object('email', 'RB-Visit-Owner@Example.com', 'sub', '33333333-3333-3333-3333-333333333370', 'role', 'authenticated')::text;
  contact text := json_build_object('email', 'rb-visit-contact@example.com', 'sub', '44444444-4444-4444-4444-444444444470', 'role', 'authenticated')::text;
  stranger text := json_build_object('email', 'rb-visit-stranger@example.com', 'sub', '55555555-5555-5555-5555-555555555570', 'role', 'authenticated')::text;
  rcp jsonb := '[{"email":"rb-visit-owner@example.com","name":"Robin Rbvisit"},{"email":"rb-visit-contact@example.com","name":"Casey Rbvisit"}]';
  sha text := repeat('0', 64);
begin
  -- the signing guard must be exactly the one expected before anything else runs: stop at once if not
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  end if;
  if to_regclass('public.appraisal_events') is null then raise exception 'STOPPED: 037 is not applied here, so 070 was not run'; end if;
  if to_regclass('public.appraisal_events_opened_once') is null then raise exception 'STOPPED: the unique index 070 replaces is not here (070 already applied?)'; end if;
  -- ── before 070 ──
  select md5(prosrc), length(prosrc), proacl::text, proconfig::text into old_body, old_len, old_acl, old_cfg from pg_proc where oid = 'public.vendor_appraisal_read(uuid, integer)'::regprocedure;
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'vendor_appraisal_read';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')), coalesce(array_agg(q.id), '{}') into ev_before, ev_ids from public.appraisal_events q;
  select count(*) into n0 from public.appraisal_events;

  -- 070: every visit to a sent appraisal is recorded, not only the first open of each copy. Tim, 19 December 2026, 8:46pm: "every time
-- they open a report, I get notified, or at least it is logged and viewable under the leads or contact log". His answers, 8:52pm, "yes,
-- as recommended": a visit is all of one person's opens of that appraisal within an hour; an email for every visit; shown on the
-- appraisal's "Sent to the vendor" card and in the lead's and the person's history; Home's Needs you one updating line per person;
-- document opens inside the appraisal stay exactly as they are (049/051, ten-minute bundles). "build it", 9:01pm.
-- Written and tested on the local stand-in only (tests/appraisal-visits-rollback.js, tests/appraisal-visits-race.js); NOT applied.
--
-- Additive. No new table, column, policy or grant. No stored row changes.
--   vendor_appraisal_read   replaced from its live body (md5 of prosrc 54f0109dab1f16678c7e637005cb3a22, 2,415 characters, the same as
--                           037's) with only the lines marked 070 changed or added. When the signed-in person may read the copy, it
--                           takes one transaction advisory lock for (the appraisal's chain, that person's lower-cased email), then
--                           records an 'opened' row only if that person has no 'opened' row on the same appraisal (chain, any version)
--                           in the last hour. The row's detail is {version, visit}: visit is that person's earlier 'opened' rows on
--                           the appraisal, plus one. It returns event_id for a new visit and null otherwise, as before, so the page asks
--                           notify (ap_event) once per visit and Tim is emailed once per visit (notified_at, unchanged). Everything
--                           else in the function is unchanged: who may read, what it returns, its security definer and search_path,
--                           and its grants (create or replace keeps them).
--   appraisal_events_opened_once   the unique index (snapshot_id, actor) where kind = 'opened' is dropped: an index only, no row is
--                           removed. Two reads at the same moment are kept to one visit by the advisory lock instead. Nothing else
--                           relied on it: only 037's vendor_appraisal_read named it (its "on conflict ... where kind = 'opened'"),
--                           checked across migrations, fn, src and tests on 19 December 2026.
--   appraisal_events_opened_visit  a plain index on (chain_id, actor, at) where kind = 'opened', for the hour check and the count.
-- appraisal_event_mine (the notify function's check) is unchanged and already lets a vendor ask about any of their own visit rows (any
-- kind but 'sent', not yet told, their own email). The 'opened' rows already there keep their detail ({version}); a missing visit reads
-- as a first visit everywhere. guard_appraisal_event and every signed-record protection are unchanged.

-- 070 review: the new body first, so no read ever runs the old body (its "on conflict") without the old index; then the index swap,
-- which waits at most five seconds for its brief lock on appraisal_events rather than queueing behind a long transaction.
set local lock_timeout = '5s';


create or replace function public.vendor_appraisal_read(p_id uuid, p_version integer default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare chain uuid; sid uuid; nid uuid; s public.appraisal_snapshots; n public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); ev bigint; plan jsonb; pl uuid;
  vn integer;   -- 070: this visit's number for this person on this appraisal
begin
  if auth.uid() is null or em = '' then raise exception 'Not found'; end if;
  chain := public.appraisal_chain_of(p_id);
  if exists (select 1 from public.appraisal_snapshots where id = p_id) then sid := p_id;
  elsif p_version is not null then select id into sid from public.appraisal_snapshots where chain_id = chain and version = p_version;
  else sid := public.appraisal_vendor_newest(chain); end if;
  if sid is null or not public.appraisal_vendor_ok(sid) then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = sid;
  nid := public.appraisal_vendor_newest(s.chain_id);
  select * into n from public.appraisal_snapshots where id = nid;
  -- 070: once per visit (all of one person's opens of this appraisal, any version, within an hour), even when two reads arrive together
  perform pg_advisory_xact_lock(hashtextextended('appraisal_visit:' || s.chain_id::text || ':' || em, 0));   -- 070
  if not exists (select 1 from public.appraisal_events e where e.chain_id = s.chain_id and e.actor = em and e.kind = 'opened' and e.at > now() - interval '1 hour') then   -- 070
    select count(*) + 1 into vn from public.appraisal_events e where e.chain_id = s.chain_id and e.actor = em and e.kind = 'opened';   -- 070
    insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail) values (s.id, s.chain_id, s.property_id, 'opened', em, jsonb_build_object('version', s.version, 'visit', vn))   -- 070
      returning id into ev;   -- 070
  end if;   -- 070
  select p.plan into plan from public.appraisal_vendor_plans p where p.chain_id = s.chain_id and p.email = em and p.superseded_at is null;
  select pl2.id into pl from public.prelistings pl2 join public.properties p on p.id = pl2.property_id
   where pl2.property_id = s.property_id and pl2.status <> 'closed' and pl2.created_at >= coalesce(p.cycle_at, '-infinity'::timestamptz)
     and lower(pl2.contact_email) = em and pl2.appraisal_id is not null and public.appraisal_chain_of(pl2.appraisal_id) = s.chain_id order by pl2.created_at desc limit 1;
  return jsonb_build_object('snapshot_id', s.id, 'chain_id', s.chain_id, 'version', s.version, 'sent_at', s.sent_at, 'sealed_at', s.sealed_at, 'seal_sha256', s.seal_sha256,
    'expires_at', public.appraisal_expires_at(s.sealed_at), 'content', s.content, 'plan', plan, 'prelisting_id', pl, 'event_id', ev,
    'asked', exists (select 1 from public.appraisal_events e where e.snapshot_id = s.id and e.kind = 'update_asked' and e.actor = em),
    'newest', jsonb_build_object('snapshot_id', n.id, 'version', n.version, 'sent_at', n.sent_at, 'expires_at', public.appraisal_expires_at(n.sealed_at)));
end $$;

drop index public.appraisal_events_opened_once;
create index appraisal_events_opened_visit on public.appraisal_events (chain_id, actor, at) where kind = 'opened';

  -- ── applying 070: the function, the index swap, nothing stored changed ──
  select md5(prosrc) into v_x from pg_proc where oid = 'public.vendor_appraisal_read(uuid, integer)'::regprocedure;
  out := out || 'body ' || old_body || ' (' || old_len || ' chars) to ' || v_x || '; ';
  out := out || 'old body was live''s: ' || (old_body = '54f0109dab1f16678c7e637005cb3a22') || '; ';
  out := out || 'grants, owner settings and security definer kept: ' || ((select proacl::text = old_acl and proconfig::text = old_cfg and prosecdef from pg_proc where oid = 'public.vendor_appraisal_read(uuid, integer)'::regprocedure)
    and has_function_privilege('authenticated', 'public.vendor_appraisal_read(uuid, integer)', 'execute') and not has_function_privilege('anon', 'public.vendor_appraisal_read(uuid, integer)', 'execute')) || '; ';
  out := out || 'index swapped: ' || (to_regclass('public.appraisal_events_opened_once') is null
    and (select indexdef from pg_indexes where schemaname = 'public' and indexname = 'appraisal_events_opened_visit') = 'CREATE INDEX appraisal_events_opened_visit ON public.appraisal_events USING btree (chain_id, actor, at) WHERE (kind = ''opened''::text)') || '; ';
  out := out || 'the other unique indexes kept: ' || ((select count(*) from pg_indexes where schemaname = 'public' and tablename = 'appraisal_events' and indexname in
    ('appraisal_events_plan_once', 'appraisal_events_proceeded_once', 'appraisal_events_update_once', 'appraisal_events_expiry_once')) = 4) || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into v_x from public.appraisal_events q;
  out := out || case when v_x = ev_before then 'existing rows untouched (' || n0 || ')' else 'AN EXISTING ROW CHANGED' end || '; ';
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into v_x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'vendor_appraisal_read';
  out := out || case when v_x = others_before then 'no other function changed' else 'ANOTHER FUNCTION CHANGED' end || '; ';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into v_x from pg_trigger where not tgisinternal;
  out := out || case when v_x = trg_before then 'every trigger unchanged' else 'A TRIGGER CHANGED' end || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into v_x from pg_policies q;
  out := out || case when v_x = pol_before then 'no policy changed' else 'A POLICY CHANGED' end || '; ';

  -- ── invented data: one property, its owner and contact, appraisal A sent as version 1 and 2, appraisals B and C sent once ──
  insert into public.properties (address) values ('RB 7 Visit Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role, source) values
    (pid, 1, 'Robin Rbvisit', 'Robin', 'rb-visit-owner@example.com', 'owner', 'agreement'),
    (pid, 2, 'Casey Rbvisit', '', 'rb-visit-contact@example.com', 'contact', 'appraisal');
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values (pid, 'RB visits A', 'RB 7 Visit Street, Rbvale', 'draft', '{}', '{}', '[]') returning id into a1;
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values (pid, 'RB visits A2', 'RB 7 Visit Street, Rbvale', 'draft', '{}', '{}', '[]') returning id into a2;
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values (pid, 'RB visits B', 'RB 7 Visit Street, Rbvale', 'draft', '{}', '{}', '[]') returning id into b1;
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values (pid, 'RB visits C', 'RB 7 Visit Street, Rbvale', 'draft', '{}', '{}', '[]') returning id into c1;
  insert into public.appraisal_versions (appraisal_id, previous_id, chain_id, made_by) values (a2, a1, a1, 'rb-test');
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, recipients, sent_by, seal_sha256) values
    (a1, a1, pid, 1, '{"address":"RB 7 Visit Street, Rbvale"}', rcp, 'rb-test', sha) returning id into s1;
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, recipients, sent_by, seal_sha256) values
    (a2, a1, pid, 2, '{"address":"RB 7 Visit Street, Rbvale"}', rcp, 'rb-test', sha) returning id into s2;
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, recipients, sent_by, seal_sha256) values
    (b1, b1, pid, 1, '{"address":"RB 7 Visit Street, Rbvale"}', rcp, 'rb-test', sha) returning id into sb;
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, recipients, sent_by, seal_sha256) values
    (c1, c1, pid, 1, '{"address":"RB 7 Visit Street, Rbvale"}', rcp, 'rb-test', sha) returning id into sc;

  -- ── the owner's first open: visit 1, its event id returned ──
  perform set_config('request.jwt.claims', owner, true);
  j := public.vendor_appraisal_read(a1, 1); e1 := (j->>'event_id')::bigint;
  out := out || 'first open: visit 1 with its id: ' || (e1 is not null and (select detail = '{"version":1,"visit":1}'::jsonb and kind = 'opened' and actor = 'rb-visit-owner@example.com' and snapshot_id = s1 and chain_id = a1
    and notified_at is null and seen_at is null from public.appraisal_events where id = e1)) || '; ';
  -- the same copy again, the newest by the plain link, and with their email in capitals: all the same visit
  j := public.vendor_appraisal_read(a1, 1); e2 := (j->>'event_id')::bigint;
  out := out || 'same-hour reopen made none: ' || (e2 is null and j->>'snapshot_id' = s1::text) || '; ';
  j := public.vendor_appraisal_read(a1); e3 := (j->>'event_id')::bigint;
  out := out || 'the other version within the hour, the same visit: ' || (e3 is null and j->>'snapshot_id' = s2::text) || '; ';
  perform set_config('request.jwt.claims', owner_caps, true);
  j := public.vendor_appraisal_read(s2); e4 := (j->>'event_id')::bigint;
  out := out || 'their email in capitals, the same person: ' || (e4 is null) || '; ';
  out := out || 'one row for all four reads: ' || ((select count(*) from public.appraisal_events where chain_id = a1 and kind = 'opened') = 1) || '; ';
  -- a second person: their own visit 1
  perform set_config('request.jwt.claims', contact, true);
  j := public.vendor_appraisal_read(a1); e5 := (j->>'event_id')::bigint;
  out := out || 'a second person is separate (their visit 1): ' || (e5 is not null and (select detail = '{"version":2,"visit":1}'::jsonb and actor = 'rb-visit-contact@example.com' from public.appraisal_events where id = e5)) || '; ';
  -- someone it wasn't sent to: still "Not found", nothing recorded
  perform set_config('request.jwt.claims', stranger, true);
  begin perform public.vendor_appraisal_read(a1); out := out || 'A STRANGER READ IT; '; exception when others then out := out || 'stranger: ' || lower(sqlerrm) || ', nothing recorded: '
    || (not exists (select 1 from public.appraisal_events where actor = 'rb-visit-stranger@example.com')) || '; '; end;

  -- ── an hour later: on appraisal B the owner's earlier visit was 61 minutes ago (a row as a read then makes it) ──
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, at, detail) values (sb, b1, pid, 'opened', 'rb-visit-owner@example.com', now() - interval '61 minutes', '{"version":1,"visit":1}');
  perform set_config('request.jwt.claims', owner, true);
  j := public.vendor_appraisal_read(b1); e6 := (j->>'event_id')::bigint;
  out := out || 'an hour later made visit 2: ' || (e6 is not null and (select detail = '{"version":1,"visit":2}'::jsonb from public.appraisal_events where id = e6)) || '; ';
  j := public.vendor_appraisal_read(b1); e7 := (j->>'event_id')::bigint;
  out := out || 'then the same visit again: ' || (e7 is null) || '; ';
  -- on appraisal C the earlier visit was 59 minutes ago, and it was an old-style row (no visit number): still the same visit
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, at, detail) values (sc, c1, pid, 'opened', 'rb-visit-owner@example.com', now() - interval '59 minutes', '{"version":1}');
  j := public.vendor_appraisal_read(c1); e8 := (j->>'event_id')::bigint;
  out := out || '59 minutes after, none: ' || (e8 is null and (select count(*) from public.appraisal_events where chain_id = c1) = 1) || '; ';
  select count(*) into made from public.appraisal_events where chain_id in (a1, b1, c1) and kind = 'opened' and at = now();
  out := out || 'visits made: ' || made || '; ';
  -- the notify function's check still lets the vendor ask about their own visit rows, and nobody else
  out := out || 'notify may ask about their own visits: ' || (public.appraisal_event_mine(e1) and public.appraisal_event_mine(e6)) || ', not another''s: ' || (not public.appraisal_event_mine(e5)) || '; ';
  -- the rest of what the read returns is as before
  out := out || 'the read returns its fields as before: ' || (select array_agg(k order by k) from jsonb_object_keys(j) k)::text || '; ';
  perform set_config('request.jwt.claims', '', true);
  out := out || 'existing rows still untouched: ' || ((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_events q where q.id = any(ev_ids)) = ev_before) || '; ';
  out := out || 'signing guard 760e3d102c39745128881f89f0bf8534 unchanged: ' || (md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before) || '.';

  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' then 'PROBLEMS: ' || (select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g')) else 'all checks passed' end || ' | ' || out;
  raise exception 'ROLLBACK %', out;
end $t$;
