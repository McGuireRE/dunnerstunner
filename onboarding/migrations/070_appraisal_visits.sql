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
