-- Local stand-in for pg_cron and pg_net (live has the real extensions), so migration 052 can be rollback-tested on the local chain.
-- Local PostgreSQL only, never live. cron.schedule records the job; net.http_post records the call instead of making it.
create schema if not exists cron;
create schema if not exists net;
create table if not exists cron.job (jobid bigserial primary key, jobname text unique, schedule text not null, command text not null);
create or replace function cron.schedule(p_name text, p_schedule text, p_command text) returns bigint language sql as $$
  insert into cron.job (jobname, schedule, command) values (p_name, p_schedule, p_command)
  on conflict (jobname) do update set schedule = excluded.schedule, command = excluded.command returning jobid $$;
create or replace function cron.unschedule(p_id bigint) returns boolean language sql as $$ delete from cron.job where jobid = p_id returning true $$;
create table if not exists net.calls (id bigserial primary key, url text, body jsonb, headers jsonb, timeout_ms int);
create or replace function net.http_post(url text, body jsonb, headers jsonb, timeout_milliseconds int default 5000) returns bigint language sql as $$
  insert into net.calls (url, body, headers, timeout_ms) values (url, body, headers, timeout_milliseconds) returning id $$;
