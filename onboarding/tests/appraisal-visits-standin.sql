-- A local PostgreSQL 16 stand-in for migration 070's tests (tests/appraisal-visits-rollback.js and tests/appraisal-visits-race.js).
-- LOCAL PostgreSQL ONLY, NEVER the live project. Run on the 037 stand-in chain (tests/appraisal-send-standin.sql says how it is built,
-- then migrations/037_appraisal_send.sql itself), then this file. Its body of vendor_appraisal_read is then live's exactly (md5 of prosrc
-- 54f0109dab1f16678c7e637005cb3a22), as is the signing guard (md5 760e3d102c39745128881f89f0bf8534).
-- It adds rows shaped as live's appraisal_events were on 19 December 2026 (read with SELECTs only; nothing was written to the live
-- project): two sent appraisals, each one version in its own chain, each sent once (a 'sent' row, notified and seen) and opened once by
-- a different person (an 'opened' row with detail {version: 1}, notified, not yet seen). Invented people and addresses only.
do $s$ declare p1 uuid; p2 uuid; a1 uuid; a2 uuid; s1 uuid; s2 uuid; begin
  insert into public.properties (address) values ('RB 1 Shape Street, Rbvale') returning id into p1;
  insert into public.properties (address) values ('RB 2 Shape Street, Rbvale') returning id into p2;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role, source) values
    (p1, 1, 'Ari Rbshape', 'Ari', 'rb-shape-one@example.com', 'owner', 'agreement'),
    (p2, 1, 'Bo Rbshape', 'Bo', 'rb-shape-two@example.com', 'owner', 'agreement'), (p2, 2, 'Cy Rbshape', 'Cy', 'rb-shape-three@example.com', 'owner', 'agreement');
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values (p1, 'RB shape one', 'RB 1 Shape Street, Rbvale', 'draft', '{}', '{}', '[]') returning id into a1;
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values (p2, 'RB shape two', 'RB 2 Shape Street, Rbvale', 'draft', '{}', '{}', '[]') returning id into a2;
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, recipients, sent_by, seal_sha256, sent_at, sealed_at) values
    (a1, a1, p1, 1, '{"address":"RB 1 Shape Street, Rbvale"}', '[{"email":"rb-shape-one@example.com","name":"Ari Rbshape"}]', 'agent-test@example.com', repeat('a', 64), now() - interval '9 days', now() - interval '9 days') returning id into s1;
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, recipients, sent_by, seal_sha256, sent_at, sealed_at) values
    (a2, a2, p2, 1, '{"address":"RB 2 Shape Street, Rbvale"}', '[{"email":"rb-shape-two@example.com","name":"Bo Rbshape"},{"email":"rb-shape-three@example.com","name":"Cy Rbshape"}]', 'agent-test@example.com', repeat('b', 64), now() - interval '5 hours', now() - interval '5 hours') returning id into s2;
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, at, detail, notified_at, seen_at, seen_by) values
    (s1, a1, p1, 'sent', 'agent-test@example.com', now() - interval '9 days', '{"to":1,"version":1}', now() - interval '9 days', now() - interval '9 days', 'agent-test@example.com'),
    (s1, a1, p1, 'opened', 'rb-shape-one@example.com', now() - interval '9 days' + interval '9 minutes', '{"version":1}', now() - interval '9 days' + interval '9 minutes', null, null),
    (s2, a2, p2, 'sent', 'agent-test@example.com', now() - interval '5 hours', '{"to":2,"version":1}', now() - interval '5 hours', now() - interval '5 hours', 'agent-test@example.com'),
    (s2, a2, p2, 'opened', 'rb-shape-three@example.com', now() - interval '35 minutes', '{"version":1}', now() - interval '35 minutes', null, null);
end $s$;
