-- Rollback test for migration 080 (tests/portal-copy-rollback.js puts the migration inside the block). One statement applies it, runs the
-- checks and then raises, which undoes it all: nothing is kept. "false", CAPITALS or STOPPED mean something was wrong. It touches no
-- existing row, sends nothing and asks for no copy. On live: send `set local statement_timeout = '20s';` in the same call, just before it.
do $t$
declare out text := ''; ok boolean; j jsonb; r record; n int; v text; id1 uuid;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'role', 'authenticated')::text;
  ver text := 'SCRAM-SHA-256$4096:' || repeat('A', 22) || '==$' || repeat('B', 43) || '=:' || repeat('C', 43) || '=';
  ver2 text := 'SCRAM-SHA-256$4096:' || repeat('D', 22) || '==$' || repeat('B', 43) || '=:' || repeat('C', 43) || '=';
  fns text[] := array['copy_role_close', 'copy_open', 'copy_running', 'copy_finish', 'copy_watch_check', 'copy_mail_claim', 'copy_mail_undo', 'agent_copy_alert_seen', 'copy_cron_secret'];
  doors text[] := array['copy_open', 'copy_running', 'copy_finish', 'copy_mail_claim', 'copy_mail_undo', 'copy_cron_secret'];
  f_before text; f_after text; p_before text; p_after text; g_before text; g_after text; c_before text; c_after text; s_before text; s_after text; l_before text; l_after text;
  morning timestamptz := ((now() at time zone 'Pacific/Auckland')::date + time '09:07') at time zone 'Pacific/Auckland';
  midnight timestamptz := ((now() at time zone 'Pacific/Auckland')::date + time '00:00') at time zone 'Pacific/Auckland';
begin
  perform set_config('lock_timeout', '3s', true);
  if to_regclass('public.copy_runs') is not null or exists (select 1 from pg_roles where rolname = 'portal_copy') or exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(fns)) then
    raise exception 'STOPPED: 080 is here already, or a name it needs is taken'; end if;
  select md5(string_agg(md5(p.prosrc) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into f_before from pg_proc p where p.pronamespace = 'public'::regnamespace;
  select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) into p_before from pg_policies x;
  select md5(string_agg(c.oid::text || coalesce(c.relacl::text, '') || c.relrowsecurity, ',' order by c.oid)) into g_before from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v');
  select md5(string_agg(x.jobname || x.schedule || x.command, '|' order by x.jobname)) into c_before from cron.job x;
  select md5(string_agg(s.name || s.value, '|' order by s.name)) into s_before from public.app_secrets s;
  select md5(string_agg(to_jsonb(x)::text, '|' order by x.rolname)) into l_before from pg_roles x;

  create role portal_copy nologin bypassrls connection limit 6;
grant pg_read_all_data to portal_copy;
alter role portal_copy set default_transaction_read_only = on;
alter role portal_copy set statement_timeout = '30min';
alter role portal_copy set idle_in_transaction_session_timeout = '3h';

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

create function public.copy_role_close() returns void
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
begin
  alter role portal_copy nologin password null;
  perform pg_terminate_backend(a.pid) from pg_stat_activity a where a.usename = 'portal_copy';
end $$;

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
  if p_ok then update public.copy_alerts set seen_at = now(), seen_by = 'a later run worked' where kind = p_kind and seen_at is null; end if;
  if p_kind = 'copy' and p_keeper_ok then update public.copy_alerts set seen_at = now(), seen_by = 'a later run worked' where kind = 'keeper' and seen_at is null; end if;
end $$;

create function public.copy_watch_check(p_now timestamptz default now()) returns boolean
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  nz timestamp := p_now at time zone 'Pacific/Auckland';
  midnight timestamptz := (date_trunc('day', p_now at time zone 'Pacific/Auckland')) at time zone 'Pacific/Auckland';
  first_good timestamptz; last_good timestamptz; keeper boolean; last_test timestamptz; test_failed boolean; wrong text[] := '{}'; k text;
begin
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

create function public.agent_copy_alert_seen(p_id uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.copy_alerts set seen_at = now(), seen_by = left(coalesce(auth.jwt()->>'email', 'agent'), 254) where id = p_id and seen_at is null;
  if not found then raise exception 'That alert is already done'; end if;
end $$;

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

perform cron.unschedule(jobid) from cron.job where jobname = 'portal-copy-watch';
perform cron.schedule('portal-copy-watch', '7,37 * * * *', $cron$select net.http_post(
  url := 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/portal-copy',
  body := jsonb_build_object('action', 'watch', 'secret', public.copy_cron_secret()),
  headers := '{"content-type":"application/json","apikey":"sb_publishable_luFnpeEPhaXWotpQiwVcVw_Yhkii6-1"}'::jsonb,
  timeout_milliseconds := 30000)
  where public.copy_watch_check()$cron$);

  -- ── what it leaves alone ──
  select md5(string_agg(md5(p.prosrc) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into f_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname <> all(fns);
  select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) into p_after from pg_policies x where x.tablename not in ('copy_runs', 'copy_alerts');
  select md5(string_agg(c.oid::text || coalesce(c.relacl::text, '') || c.relrowsecurity, ',' order by c.oid)) into g_after from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v') and c.relname not in ('copy_runs', 'copy_alerts');
  select md5(string_agg(x.jobname || x.schedule || x.command, '|' order by x.jobname)) into c_after from cron.job x where x.jobname <> 'portal-copy-watch';
  select md5(string_agg(s.name || s.value, '|' order by s.name)) into s_after from public.app_secrets s where s.name <> 'portal_copy_cron';
  select md5(string_agg(to_jsonb(x)::text, '|' order by x.rolname)) into l_after from pg_roles x where x.rolname <> 'portal_copy';
  out := out || 'no other function, policy, grant, timed job, secret or role changed: ' || (f_before is not distinct from f_after and p_before is not distinct from p_after and g_before is not distinct from g_after
    and c_before is not distinct from c_after and s_before is not distinct from s_after and l_before is not distinct from l_after) || '; ';

  -- ── who may do what ──
  select * into r from pg_roles where rolname = 'portal_copy';
  out := out || 'the reading role can''t sign in, and is not an owner of anything: ' || (not r.rolcanlogin and not r.rolsuper and not r.rolcreaterole and not r.rolcreatedb and not r.rolreplication and r.rolbypassrls and r.rolconnlimit = 6
      ) || '; ';
  out := out || 'it reads every table and changes none: ' || (
    not exists (select 1 from pg_class c where c.relnamespace in ('public'::regnamespace, 'auth'::regnamespace) and c.relkind = 'r' and not has_table_privilege('portal_copy', c.oid, 'select'))
    and not exists (select 1 from pg_class c where c.relnamespace in ('public'::regnamespace, 'auth'::regnamespace) and c.relkind = 'r' and has_table_privilege('portal_copy', c.oid, 'insert, update, delete, truncate'))) || '; ';
  out := out || 'the door''s are the service role''s only, Done is signed-in only, the rest nobody''s: ' || (
    (select bool_and(has_function_privilege('service_role', p.oid, 'execute') = (p.proname = any(doors)) and has_function_privilege('authenticated', p.oid, 'execute') = (p.proname = 'agent_copy_alert_seen') and not has_function_privilege('anon', p.oid, 'execute')
        and p.prosecdef and exists (select 1 from unnest(p.proconfig) k where k like 'search_path=%')) and count(*) = 9 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(fns))) || '; ';
  out := out || 'its sessions start read only: ' || (select 'default_transaction_read_only=on' = any(rolconfig) from pg_roles where rolname = 'portal_copy') || '; ';
  ok := true;
  perform set_config('request.jwt.claims', '{"email":"nobody@example.com","role":"authenticated"}', true); set local role authenticated;
  begin select count(*) into n from public.copy_runs; if n > 0 then ok := false; end if; exception when insufficient_privilege then ok := false; end;
  begin insert into public.copy_alerts (kind) values ('copy'); ok := false; exception when insufficient_privilege then null; end;
  begin perform public.agent_copy_alert_seen(gen_random_uuid()); ok := false; exception when others then if sqlerrm <> 'Agent only' then ok := false; end if; end;
  begin perform public.copy_cron_secret(); ok := false; exception when insufficient_privilege then null; end;
  set local role anon;
  begin perform 1 from public.copy_alerts; ok := false; exception when insufficient_privilege then null; end;
  reset role;
  out := out || 'a stranger sees and does nothing: ' || ok || '; ';

  -- ── a night ──
  set local role service_role;
  ok := true;
  begin perform public.copy_open('copy', 1, 1, 'password'); ok := false; exception when raise_exception then null; end;
  begin perform public.copy_open('copy', 1, 1, null); ok := false; exception when raise_exception then null; end;
  begin perform public.copy_open('test', 1, 1, ver); ok := false; exception when raise_exception then null; end;
  begin perform public.copy_open('copy', 1, 1, ver || ''' superuser'); ok := false; exception when raise_exception then null; end;
  begin perform public.copy_open('other', 1, 1, ver); ok := false; exception when raise_exception then null; end;
  begin perform public.copy_open(null, 1, 1, null); ok := false; exception when raise_exception then null; end;
  out := out || 'a bad ask is refused: ' || ok || '; ';
  perform public.copy_open('copy', 1, 1, ver);
  reset role;
  select * into r from pg_roles where rolname = 'portal_copy';
  out := out || 'open: it can sign in for three hours: ' || (r.rolcanlogin and r.rolvaliduntil = now() + interval '3 hours') || '; ';
  ok := public.copy_running('copy', 1, 1) and not public.copy_running('copy', 1, 2) and not public.copy_running('test', 1, 1) and not public.copy_running('copy', 2, 1);
  begin perform public.copy_open('copy', 1, 1, ver2); ok := false; exception when unique_violation then null; end;
  out := out || 'one opening a run: ' || ok || '; ';
  perform public.copy_finish('copy', 1, 1, true, null, '{"files": 3}');
  ok := not public.copy_running('copy', 1, 1) and (select not rolcanlogin from pg_roles where rolname = 'portal_copy');
  begin perform public.copy_finish('copy', 1, 1, false, null, null); ok := false; exception when raise_exception then null; end;
  out := out || 'finished: shut, and the record can''t be changed after: ' || ok || '; ';

  -- ── the morning check (times are given, not waited for) ──
  update public.copy_runs set finished_at = midnight + interval '2 hours';
  out := out || 'a copy since midnight: all quiet: ' || (not public.copy_watch_check(morning) and not exists (select 1 from public.copy_alerts)) || '; ';
  out := out || 'next day before nine and after eight: nothing yet: ' || (not public.copy_watch_check(morning + interval '23 hours') and not public.copy_watch_check(morning + interval '35 hours') and not exists (select 1 from public.copy_alerts)) || '; ';
  ok := public.copy_watch_check(morning + interval '1 day');
  select count(*), min(kind) into n, v from public.copy_alerts;
  out := out || 'next day at seven past nine with no copy: one alert, email due: ' || (ok and n = 1 and v = 'copy' and (select last_good_at = midnight + interval '2 hours' from public.copy_alerts)) || '; ';
  perform public.copy_watch_check(morning + interval '1 day 30 minutes');
  j := public.copy_mail_claim();
  out := out || 'checked again: still one; claimed for email once: ' || ((select count(*) from public.copy_alerts) = 1 and jsonb_array_length(j) = 1 and j->0->>'kind' = 'copy' and jsonb_array_length(public.copy_mail_claim()) = 0
    and not public.copy_watch_check(morning + interval '1 day 1 hour')) || '; ';
  perform public.copy_mail_undo(array[(j->0->>'id')::uuid]);
  out := out || 'an email that didn''t go is due again: ' || (public.copy_watch_check(morning + interval '1 day 1 hour') and jsonb_array_length(public.copy_mail_claim()) = 1) || '; ';
  select id into id1 from public.copy_alerts;
  perform set_config('request.jwt.claims', agent, true); set local role authenticated;
  ok := (select count(*) from public.copy_alerts) = 1; perform public.agent_copy_alert_seen(id1);
  begin perform public.agent_copy_alert_seen(id1); ok := false; exception when raise_exception then null; end;
  reset role;
  perform public.copy_watch_check(morning + interval '1 day 2 hours');
  out := out || 'Tim sees it and ticks it once; not back the same day: ' || (ok and not exists (select 1 from public.copy_alerts where seen_at is null)) || '; ';
  perform public.copy_watch_check(morning + interval '2 days');
  out := out || 'back the next day if still wrong: ' || (select count(*) = 1 from public.copy_alerts where seen_at is null) || '; ';
  -- a failed run is not a copy; a good one settles it
  perform public.copy_open('copy', 2, 1, ver); perform public.copy_finish('copy', 2, 1, false, null, '{"why": "x"}');
  ok := exists (select 1 from public.copy_alerts where seen_at is null);
  perform public.copy_open('copy', 2, 2, ver); perform public.copy_finish('copy', 2, 2, true, false, '{}');
  out := out || 'a failed run leaves it, a good one settles it: ' || (ok and not exists (select 1 from public.copy_alerts where seen_at is null and kind = 'copy')) || '; ';
  update public.copy_runs set finished_at = midnight + interval '26 hours' where run_id = 2;
  perform public.copy_watch_check(morning + interval '1 day');
  out := out || 'the clean-up in Auckland has stopped: ' || exists (select 1 from public.copy_alerts where seen_at is null and kind = 'keeper') || '; ';
  perform public.copy_open('copy', 4, 1, ver); perform public.copy_finish('copy', 4, 1, false, true, '{}');
  out := out || 'it is settled once it reports again, even on a night with a problem file: ' || (not exists (select 1 from public.copy_alerts where seen_at is null and kind = 'keeper')) || '; ';
  delete from public.copy_alerts where true;
  update public.copy_runs set keeper_ok = true, finished_at = morning + interval '36 days' - interval '7 hours' where run_id = 2 and attempt = 2;
  perform public.copy_watch_check(morning + interval '36 days');
  out := out || 'no test restore in 35 days: ' || exists (select 1 from public.copy_alerts where seen_at is null and kind = 'test' and last_good_at is null) || '; ';
  perform public.copy_open('test', 9, 1); out := out || 'a test restore never opens the reading role: ' || (select not rolcanlogin from pg_roles where rolname = 'portal_copy');
  perform public.copy_finish('test', 9, 1, true, null, '{}');
  out := out || ', and settles its alert: ' || (not exists (select 1 from public.copy_alerts where seen_at is null)) || '; ';
  -- a run that died: the role is shut by the check, at any hour
  perform public.copy_open('copy', 3, 1, ver);
  perform public.copy_watch_check(((now() + interval '4 hours') at time zone 'Pacific/Auckland')::timestamp at time zone 'Pacific/Auckland');
  out := out || 'a run that never finished is shut after three hours: ' || (select not rolcanlogin from pg_roles where rolname = 'portal_copy') || '; ';
  out := out || 'the watch''s job and secret are there: ' || (exists (select 1 from cron.job where jobname = 'portal-copy-watch' and schedule = '7,37 * * * *') and length(public.copy_cron_secret()) = 64) || '; ';
  raise exception 'ROLLBACK % wrong: %', (length(out) - length(replace(out, ': false', ''))) / 7, out;
end $t$;
