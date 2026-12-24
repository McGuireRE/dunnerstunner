-- Just enough of the live database for migration 080 to run on a local PostgreSQL (never live). Then run cron-standin.sql.
do $$ begin
  create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
exception when duplicate_object then null; end $$;
create schema auth;
create function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb $$;
grant usage on schema auth to anon, authenticated, service_role;
-- as on live: everything made in public is open to all three until it is taken away
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant all on functions to anon, authenticated, service_role;
create table public.agents (email text primary key, created_at timestamptz default now());
insert into public.agents values ('agent-test@example.com');
create function public.is_agent() returns boolean language sql stable security definer set search_path = public as $$ select exists (select 1 from public.agents a where lower(a.email) = lower(coalesce(auth.jwt()->>'email', ''))) $$;
create table public.app_secrets (name text primary key, value text not null);
alter table public.app_secrets enable row level security;
revoke all on public.app_secrets from public, anon, authenticated, service_role;
