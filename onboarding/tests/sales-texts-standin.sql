-- A local PostgreSQL stand-in addition for migration 071's rollback test (tests/sales-texts-rollback.js). LOCAL PostgreSQL ONLY, NEVER
-- the live project (live has pg_cron, pg_net and app_secrets already). Run on the sales report chain (tests/sales-report-standin.sql
-- says how it is built: the leads chain to 063, then that file), then 068 and 069, then this file, then the block. 071 reads
-- app_secrets (052, made straight on live with no policies and nothing granted) and schedules two cron jobs: this adds the pg_cron and
-- pg_net stand-in (tests/cron-standin.sql: cron.schedule records the job, net.http_post records the call instead of making it) and
-- 052's table exactly as 052 made it. Build: psql -v ON_ERROR_STOP=1 -f this file (from the onboarding folder, for \ir).
\ir cron-standin.sql
create table if not exists public.app_secrets (
  name text primary key check (name ~ '^[a-z0-9_]{1,60}$'),
  value text not null check (length(value) >= 32),
  created_at timestamptz not null default now()
);
alter table public.app_secrets enable row level security;
revoke all on table public.app_secrets from public, anon, authenticated, service_role;
