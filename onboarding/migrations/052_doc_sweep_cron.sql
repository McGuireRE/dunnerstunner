-- 052: document-open emails arrive on time even when nobody visits a page (follow-up to 051).
--   A pg_cron job, "appraisal-doc-sweep", runs every 5 minutes. When a batch of a vendor's document opens is due (appraisal_doc_opens_due),
--   it posts {type: ap_doc_sweep, mode: cron, secret} to the notify function, which checks the secret and sends each due batch once
--   (appraisal_doc_opens_claim still takes a batch once, so the page-triggered sweep and this job can never send the same batch twice).
--   The secret is made here, by the database, the first time this runs, and is never in the repo or a test. It lives in app_secrets
--   (Row Level Security on, no policies, nothing granted to anyone), read only by security-definer code: the cron job's own command
--   (run by the database owner) and appraisal_cron_secret(), which only the service role (the notify function) may call.
--   pg_cron and pg_net are already enabled on the live project (cron job ql-owner-updates uses them), so this does not create them.
--   Additive only: one new table, one new function, one cron job. Nothing existing changes.

create table if not exists public.app_secrets (
  name text primary key check (name ~ '^[a-z0-9_]{1,60}$'),
  value text not null check (length(value) >= 32),
  created_at timestamptz not null default now()
);
alter table public.app_secrets enable row level security;
revoke all on table public.app_secrets from public, anon, authenticated, service_role;

-- 256 bits from two random UUIDs (gen_random_uuid uses the strong random source): 64 hex characters. Kept if it already exists.
insert into public.app_secrets (name, value)
  values ('appraisal_doc_sweep_cron', replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', ''))
  on conflict (name) do nothing;

-- the notify function (service role) reads the secret to check the cron job's call; nobody else may
create or replace function public.appraisal_cron_secret() returns text
language sql stable security definer set search_path = public as $$
  select value from public.app_secrets where name = 'appraisal_doc_sweep_cron'
$$;
revoke all on function public.appraisal_cron_secret() from public, anon, authenticated;
grant execute on function public.appraisal_cron_secret() to service_role;

-- every 5 minutes; posts only when a batch is due, so a quiet day makes no calls. 30 seconds to answer (pg_net's default of 5 could
-- cut a sweep off after its batch was claimed)
select cron.unschedule(jobid) from cron.job where jobname = 'appraisal-doc-sweep';
select cron.schedule('appraisal-doc-sweep', '*/5 * * * *', $cron$select net.http_post(
  url := 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/notify',
  body := jsonb_build_object('type', 'ap_doc_sweep', 'mode', 'cron', 'secret', public.appraisal_cron_secret()),
  headers := '{"content-type":"application/json","apikey":"sb_publishable_luFnpeEPhaXWotpQiwVcVw_Yhkii6-1"}'::jsonb,
  timeout_milliseconds := 30000)
  where jsonb_array_length(public.appraisal_doc_opens_due()) > 0$cron$);
