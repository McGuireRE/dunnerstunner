-- 080: the nightly portal copy, the portal's side (Tim, 25 December 2026: "Build it, AWS Auckland"). The number is provisional until go-live.
--   A job in a private repository copies the whole database and every uploaded file to storage in Auckland each night. This file gives it:
--   1. portal_copy, a database role that can read everything and change nothing. It can't sign in at all, except while a copy runs: the
--      portal-copy function asks for it to be opened with a one-time password (only its SCRAM verifier ever reaches the database), and it
--      closes when the job says it has finished, or after three hours.
--   2. copy_runs: one line per nightly copy and per test restore.
--   3. copy_alerts, and a check every morning from 9am: if no copy finished since midnight, a test restore failed or is overdue, or the
--      clean-up in Auckland has stopped, Tim gets one line in Needs you and one email. It is separate from the job on purpose, so a night
--      that never started is caught too. Nothing is raised before the first good copy.
--   Additive only: two new tables, one role, new functions, one cron job, one secret made here by the database. Nothing existing changes.
-- To undo: select cron.unschedule('portal-copy-watch'); drop the functions below; drop table public.copy_alerts, public.copy_runs;
--   delete from public.app_secrets where name = 'portal_copy_cron'; revoke pg_read_all_data from portal_copy; drop role portal_copy.

-- ═══════════════ the reading role ═══════════════
create role portal_copy nologin bypassrls connection limit 6;
grant pg_read_all_data to portal_copy;
alter role portal_copy set default_transaction_read_only = on;
alter role portal_copy set statement_timeout = '30min';
alter role portal_copy set idle_in_transaction_session_timeout = '3h';

-- ═══════════════ the record of each run ═══════════════
create table public.copy_runs (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('copy', 'test')),
  run_id bigint not null check (run_id > 0),
  attempt integer not null check (attempt > 0),
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  ok boolean,
  keeper_ok boolean,                                         -- false: the clean-up in Auckland has not reported lately
  detail jsonb not null default '{}'::jsonb check (jsonb_typeof(detail) = 'object' and length(detail::text) <= 4000),
  check ((finished_at is null) = (ok is null)),
  unique (kind, run_id, attempt)
);
create index copy_runs_recent_idx on public.copy_runs (kind, finished_at desc);
create table public.copy_alerts (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('copy', 'test', 'keeper')),
  last_good_at timestamptz,
  raised_at timestamptz not null default now(),
  mailed_at timestamptz,
  seen_at timestamptz,
  seen_by text check (length(seen_by) <= 254)
);
create unique index copy_alerts_open_idx on public.copy_alerts (kind) where seen_at is null;
alter table public.copy_runs enable row level security;
alter table public.copy_alerts enable row level security;
create policy copy_runs_agent_read on public.copy_runs for select to authenticated using (public.is_agent());
create policy copy_alerts_agent_read on public.copy_alerts for select to authenticated using (public.is_agent());
revoke all on public.copy_runs, public.copy_alerts from public, anon, authenticated, service_role;
grant select on public.copy_runs, public.copy_alerts to authenticated;

-- ═══════════════ what the portal-copy function may ask (service role only) ═══════════════
-- shut the role: no sign-in, no password, and anything it still has open is ended
create function public.copy_role_close() returns void
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
begin
  alter role portal_copy nologin password null;
  perform pg_terminate_backend(a.pid) from pg_stat_activity a where a.usename = 'portal_copy';
end $$;

-- a run starts. A copy needs the reading role, so it brings a one-time password's verifier; a test restore never touches the database.
create function public.copy_open(p_kind text, p_run bigint, p_attempt integer, p_verifier text default null) returns uuid
language plpgsql security definer set search_path = public, pg_temp as $$
declare r uuid;
begin
  if p_kind is null or p_kind not in ('copy', 'test') then raise exception 'Unknown kind of run'; end if;
  if (p_kind = 'copy') is distinct from (p_verifier is not null) then raise exception 'A copy needs a verifier, a test must not have one'; end if;
  if p_verifier is not null and p_verifier !~ '^SCRAM-SHA-256\$4096:[A-Za-z0-9+/]{22}==\$[A-Za-z0-9+/]{43}=:[A-Za-z0-9+/]{43}=$' then raise exception 'That is not a verifier'; end if;
  insert into public.copy_runs (kind, run_id, attempt) values (p_kind, p_run, p_attempt) returning id into r;   -- once per run: a second ask is refused
  if p_kind = 'copy' then
    perform public.copy_role_close();
    execute format('alter role portal_copy login password %L valid until %L', p_verifier, now() + interval '3 hours');
  end if;
  return r;
end $$;

-- is this run open right now? (asked before file links are handed out)
create function public.copy_running(p_kind text, p_run bigint, p_attempt integer) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from public.copy_runs c where c.kind = p_kind and c.run_id = p_run and c.attempt = p_attempt
    and c.finished_at is null and c.started_at > now() - interval '3 hours')
$$;

create function public.copy_finish(p_kind text, p_run bigint, p_attempt integer, p_ok boolean, p_keeper_ok boolean, p_detail jsonb) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if p_ok is null then raise exception 'Say whether it worked'; end if;
  if p_kind = 'copy' then perform public.copy_role_close(); end if;
  update public.copy_runs set finished_at = now(), ok = p_ok, keeper_ok = p_keeper_ok, detail = coalesce(p_detail, '{}'::jsonb)
    where kind = p_kind and run_id = p_run and attempt = p_attempt and finished_at is null;
  if not found then raise exception 'No such run is open'; end if;
  -- a good run settles its own alert, so Needs you never shows a problem that has passed
  if p_ok then update public.copy_alerts set seen_at = now(), seen_by = 'a later run worked' where kind = p_kind and seen_at is null; end if;
  if p_kind = 'copy' and p_keeper_ok then update public.copy_alerts set seen_at = now(), seen_by = 'a later run worked' where kind = 'keeper' and seen_at is null; end if;
end $$;

-- ═══════════════ the morning check ═══════════════
-- raises what is wrong (one open alert a kind, at most one new one a day), and says whether an email is due. p_now is for the tests.
create function public.copy_watch_check(p_now timestamptz default now()) returns boolean
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  nz timestamp := p_now at time zone 'Pacific/Auckland';
  midnight timestamptz := (date_trunc('day', p_now at time zone 'Pacific/Auckland')) at time zone 'Pacific/Auckland';
  first_good timestamptz; last_good timestamptz; keeper boolean; last_test timestamptz; test_failed boolean; wrong text[] := '{}'; k text;
begin
  -- a copy that never said it had finished must not leave the reading role open
  if exists (select 1 from pg_roles where rolname = 'portal_copy' and rolcanlogin and rolvaliduntil < p_now) then perform public.copy_role_close(); end if;
  if nz::time < '09:00' or nz::time >= '20:00' then return false; end if;
  select min(finished_at), max(finished_at) into first_good, last_good from public.copy_runs where kind = 'copy' and ok;
  if first_good is null then return false; end if;
  select keeper_ok into keeper from public.copy_runs where kind = 'copy' and keeper_ok is not null order by finished_at desc limit 1;   -- said on a night with a problem file too
  select max(finished_at) into last_test from public.copy_runs where kind = 'test' and ok;
  select not ok into test_failed from public.copy_runs where kind = 'test' and ok is not null order by finished_at desc limit 1;
  if last_good < midnight then wrong := wrong || 'copy'::text; end if;
  if coalesce(test_failed, false) or coalesce(last_test, first_good) < p_now - interval '35 days' then wrong := wrong || 'test'::text; end if;
  if keeper is false then wrong := wrong || 'keeper'::text; end if;
  foreach k in array wrong loop
    if not exists (select 1 from public.copy_alerts a where a.kind = k and (a.seen_at is null or a.raised_at >= midnight)) then
      insert into public.copy_alerts (kind, last_good_at, raised_at) values (k, case k when 'test' then last_test else last_good end, p_now) on conflict do nothing;
    end if;
  end loop;
  return exists (select 1 from public.copy_alerts a where a.seen_at is null and (a.mailed_at is null or a.mailed_at < p_now - interval '3 days'));
end $$;

-- the function takes the alerts to email, once each (and again every three days while one stays open); put back if the email didn't go
create function public.copy_mail_claim() returns jsonb
language sql security definer set search_path = public, pg_temp as $$
  with c as (update public.copy_alerts a set mailed_at = now() where a.seen_at is null and (a.mailed_at is null or a.mailed_at < now() - interval '3 days')
    returning a.id, a.kind, a.last_good_at)
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'kind', c.kind, 'last_good_at', c.last_good_at) order by c.kind), '[]'::jsonb) from c
$$;
create function public.copy_mail_undo(p_ids uuid[]) returns void
language sql security definer set search_path = public, pg_temp as $$
  update public.copy_alerts set mailed_at = null where id = any(p_ids)
$$;

-- Tim ticks Done in Needs you
create function public.agent_copy_alert_seen(p_id uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.copy_alerts set seen_at = now(), seen_by = left(coalesce(auth.jwt()->>'email', 'agent'), 254) where id = p_id and seen_at is null;
  if not found then raise exception 'That alert is already done'; end if;
end $$;

-- the watch's secret, made here and never in the repository (052's app_secrets: no policies, nothing granted)
insert into public.app_secrets (name, value)
  values ('portal_copy_cron', replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', ''))
  on conflict (name) do nothing;
create function public.copy_cron_secret() returns text
language sql stable security definer set search_path = public, pg_temp as $$
  select value from public.app_secrets where name = 'portal_copy_cron'
$$;

revoke all on function public.copy_role_close(), public.copy_open(text, bigint, integer, text), public.copy_running(text, bigint, integer),
  public.copy_finish(text, bigint, integer, boolean, boolean, jsonb), public.copy_watch_check(timestamptz), public.copy_mail_claim(),
  public.copy_mail_undo(uuid[]), public.agent_copy_alert_seen(uuid), public.copy_cron_secret() from public, anon, authenticated, service_role;
grant execute on function public.copy_open(text, bigint, integer, text), public.copy_running(text, bigint, integer),
  public.copy_finish(text, bigint, integer, boolean, boolean, jsonb), public.copy_mail_claim(), public.copy_mail_undo(uuid[]),
  public.copy_cron_secret() to service_role;
grant execute on function public.agent_copy_alert_seen(uuid) to authenticated;

-- at 7 and 37 minutes past: the check does nothing outside 9am to 8pm in Dunedin, and a call is made only when an email is due
select cron.unschedule(jobid) from cron.job where jobname = 'portal-copy-watch';
select cron.schedule('portal-copy-watch', '7,37 * * * *', $cron$select net.http_post(
  url := 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/portal-copy',
  body := jsonb_build_object('action', 'watch', 'secret', public.copy_cron_secret()),
  headers := '{"content-type":"application/json","apikey":"sb_publishable_luFnpeEPhaXWotpQiwVcVw_Yhkii6-1"}'::jsonb,
  timeout_milliseconds := 30000)
  where public.copy_watch_check()$cron$);
