-- Rollback test for migration 052 (a five-minute cron job so document-open emails reach Tim even when nobody visits a page). Run with
-- onboarding/tests/doc-sweep-cron-rollback.js, which puts the whole migration inside the block, so one statement applies it, runs the
-- checks and then raises, which undoes it all. Nothing is kept. Lower case reads as expected; CAPITALS mean something was wrong. Needs
-- the stand-in chain to 051 and tests/cron-standin.sql (local PostgreSQL only, never live). Invented data only (marked RB).
-- The secret is never printed: only its length and shape are checked.
do $t$
declare out text := ''; x text; j jsonb; pid uuid; aid uuid; sid uuid; n int; s1 text; s2 text; cmd text;
  others_before text; trg_before text; snaps_before text;
  vendor text := '{"sub":"00000000-0000-4000-8000-0000000000e1","email":"rb-owner@example.com","role":"authenticated"}';
  agentj text := '{"sub":"00000000-0000-4000-8000-0000000000e3","email":"rb-agent@example.com","role":"authenticated"}';
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent') on conflict do nothing;
  insert into public.properties (address) values ('RB 7 Clock Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, email, role) values (pid, 1, 'Robin Rbowner', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, status, prepared_on, setup, fields, sections) values
    (pid, 'RB cron', 'RB 7 Clock Street, Rbvale', 'draft', '2026-11-20', '{"v":1,"header":"own"}', '{"ranges":[{"key":"A","option":"Your home","low":500000,"high":540000}]}', '[]') returning id into aid;
  j := public.appraisal_snapshot_build(aid, null);
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, paths, recipients, sent_by, seal_sha256)
    values (aid, aid, pid, 1, j->'content', j->'paths', '[{"email":"rb-owner@example.com"}]', 'rb-agent@example.com', repeat('c', 64)) returning id into sid;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select string_agg(tgrelid::regclass::text || '.' || tgname || '.' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select coalesce(string_agg(to_jsonb(s)::text, '|' order by id), '') into snaps_before from public.appraisal_snapshots s;

  $mig$__MIGRATION__$mig$;

  -- nothing existing changed
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'appraisal_cron_secret';
  if x is not distinct from others_before then out := out || 'every existing function unchanged; '; else out := out || 'A FUNCTION CHANGED; '; end if;
  select string_agg(tgrelid::regclass::text || '.' || tgname || '.' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal;
  if x is not distinct from trg_before then out := out || 'triggers unchanged; '; else out := out || 'TRIGGERS CHANGED; '; end if;
  select coalesce(string_agg(to_jsonb(s)::text, '|' order by id), '') into x from public.appraisal_snapshots s;
  if x is not distinct from snaps_before then out := out || 'sealed copies unchanged; '; else out := out || 'A SEALED COPY CHANGED; '; end if;

  -- the secret: made by the database, 64 hex characters, kept if it already exists
  select value into s1 from public.app_secrets where name = 'appraisal_doc_sweep_cron';
  if s1 ~ '^[0-9a-f]{64}$' then out := out || 'secret made, 64 hex characters; '; else out := out || 'SECRET SHAPE WRONG (length ' || coalesce(length(s1), 0) || '); '; end if;
  insert into public.app_secrets (name, value) values ('appraisal_doc_sweep_cron', replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '')) on conflict (name) do nothing;
  select value into s2 from public.app_secrets where name = 'appraisal_doc_sweep_cron';
  if s1 = s2 then out := out || 'running it again keeps the same secret; '; else out := out || 'SECRET REPLACED ON RERUN; '; end if;
  select relrowsecurity into strict x from pg_class where oid = 'public.app_secrets'::regclass;
  if x = 'true' and not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'app_secrets') then out := out || 'row level security on, no policies; '; else out := out || 'APP_SECRETS OPEN; '; end if;
  if not has_table_privilege('anon', 'public.app_secrets', 'select') and not has_table_privilege('authenticated', 'public.app_secrets', 'select')
     and not has_table_privilege('service_role', 'public.app_secrets', 'select') then out := out || 'nobody is granted the table; '; else out := out || 'THE TABLE IS GRANTED; '; end if;
  if not has_function_privilege('anon', 'public.appraisal_cron_secret()', 'execute') and not has_function_privilege('authenticated', 'public.appraisal_cron_secret()', 'execute')
     and has_function_privilege('service_role', 'public.appraisal_cron_secret()', 'execute') then out := out || 'only the service role may read the secret; '; else out := out || 'SECRET FUNCTION GRANTS WRONG; '; end if;
  if public.appraisal_cron_secret() = s1 then out := out || 'the function returns it; '; else out := out || 'SECRET FUNCTION WRONG; '; end if;

  -- a vendor and Tim, signed in, can read neither the table nor the secret
  perform set_config('request.jwt.claims', vendor, true); execute 'set local role authenticated';
  begin perform value from public.app_secrets; out := out || 'A VENDOR READ THE TABLE; '; exception when insufficient_privilege then out := out || 'a vendor can''t read the table; '; end;
  begin perform public.appraisal_cron_secret(); out := out || 'A VENDOR READ THE SECRET; '; exception when insufficient_privilege then out := out || 'a vendor can''t read the secret; '; end;
  perform set_config('request.jwt.claims', agentj, true);
  begin perform value from public.app_secrets; out := out || 'TIM''S TOKEN READ THE TABLE; '; exception when insufficient_privilege then out := out || 'nor can Tim''s signed-in token; '; end;
  begin perform public.appraisal_cron_secret(); out := out || 'TIM''S TOKEN READ THE SECRET; '; exception when insufficient_privilege then out := out || 'nor the secret; '; end;
  execute 'set local role anon';
  begin perform public.appraisal_cron_secret(); out := out || 'ANON READ THE SECRET; '; exception when insufficient_privilege then out := out || 'nor anyone signed out; '; end;
  execute 'reset role'; perform set_config('request.jwt.claims', '', true);

  -- the job: once, every five minutes, and its command holds no secret, only the call that reads it
  select count(*) into n from cron.job where jobname = 'appraisal-doc-sweep';
  select command into cmd from cron.job where jobname = 'appraisal-doc-sweep' and schedule = '*/5 * * * *';
  if n = 1 and cmd is not null then out := out || 'one job, every five minutes; '; else out := out || 'JOB WRONG (' || n || '); '; end if;
  if position(s1 in cmd) = 0 and cmd like '%public.appraisal_cron_secret()%' and cmd like '%/functions/v1/notify%' and cmd like '%ap_doc_sweep%' then out := out || 'the job reads the secret when it runs and never holds it; '; else out := out || 'JOB COMMAND WRONG; '; end if;
  perform cron.unschedule(jobid) from cron.job where jobname = 'appraisal-doc-sweep';
  perform cron.schedule('appraisal-doc-sweep', '*/5 * * * *', cmd);
  select count(*) into n from cron.job where jobname = 'appraisal-doc-sweep';
  if n = 1 then out := out || 'rescheduling leaves one job; '; else out := out || 'TWO JOBS; '; end if;

  -- running the job: no call while nothing is due; one call, with the secret, once a batch is due
  delete from net.calls;
  execute cmd;
  select count(*) into n from net.calls;
  if n = 0 then out := out || 'nothing due, no call; '; else out := out || 'CALLED WITH NOTHING DUE; '; end if;
  insert into public.appraisal_doc_opens (snapshot_id, chain_id, property_id, item, title, actor, at) values
    (sid, aid, pid, 'packages', 'Marketing packages', 'rb-owner@example.com', now() - interval '11 minutes');
  execute cmd;
  select count(*) into n from net.calls;
  select body::text into x from net.calls order by id desc limit 1;
  if n = 1 and (x::jsonb)->>'type' = 'ap_doc_sweep' and (x::jsonb)->>'mode' = 'cron' and (x::jsonb)->>'secret' = s1 then out := out || 'a due batch makes one call to notify, with the secret; '; else out := out || 'CALL WRONG (' || n || '); '; end if;
  if (select timeout_ms from net.calls order by id desc limit 1) = 30000 then out := out || 'with 30 seconds to answer; '; else out := out || 'TIMEOUT NOT 30 SECONDS; '; end if;
  -- the batch is still claimed once, whoever asks first
  j := public.appraisal_doc_opens_claim(sid, 'rb-owner@example.com');
  if j is not null and public.appraisal_doc_opens_claim(sid, 'rb-owner@example.com') is null then out := out || 'claimed once; '; else out := out || 'CLAIM WRONG; '; end if;
  delete from net.calls; execute cmd;
  select count(*) into n from net.calls;
  if n = 0 then out := out || 'once sent, the job goes quiet; '; else out := out || 'CALLED AGAIN AFTER SENDING; '; end if;

  raise exception 'ROLLBACK %', out;
end $t$;
