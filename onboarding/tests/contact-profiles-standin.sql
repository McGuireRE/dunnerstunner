-- A local PostgreSQL stand-in addition for migration 072's rollback and race tests (tests/contact-profiles-rollback.js,
-- tests/contact-profiles-race.js). LOCAL PostgreSQL ONLY, NEVER the live project (live has all of this already).
-- Chain: tests/sales-texts-standin.sql says how the stand-in is built to 071 (tests/person-files-rollback.sql's chain to 063, where
-- 063 needs storage.foldername, which the rollback test of 063 makes when it is missing; then tests/sales-report-standin.sql, 068, 069,
-- tests/sales-texts-standin.sql and 071), then this file, then the block.
-- 072 reads appraisal_snapshots (037, not in the people chain) to say whether an appraisal sent to an old email won't open any more.
-- This is its LIVE definition, read with SELECTs on pg_catalog and information_schema on 21 December 2026 (nothing was written to the
-- live project): every column, default, check, key and index, Row Level Security with its one agent read policy, the table's grants,
-- and its guard trigger with its function word for word (rows are kept and never change). appraisal_views is in the chain (leads-standin).
-- Not here: live's prelisting_appraisal_kept trigger (before update of appraisal_id on prelistings), as the chain's prelistings has no
-- appraisal_id (037); 072 writes prelistings.contact_email only, never appraisal_id, so on live it never fires either.
-- Build: psql -v ON_ERROR_STOP=1 -f this file.
create table public.appraisal_snapshots (
  id uuid not null default gen_random_uuid() primary key,
  appraisal_id uuid not null unique references public.appraisal_views(id),
  chain_id uuid not null references public.appraisal_views(id),
  property_id uuid not null references public.properties(id),
  version integer not null check (version >= 1 and version <= 1000),
  content jsonb not null check (jsonb_typeof(content) = 'object' and length(content::text) <= 2000000),
  paths jsonb not null default '[]'::jsonb check (jsonb_typeof(paths) = 'array' and jsonb_array_length(paths) <= 600),
  recipients jsonb not null check (jsonb_typeof(recipients) = 'array' and jsonb_array_length(recipients) >= 1 and jsonb_array_length(recipients) <= 10),
  left_out jsonb not null default '[]'::jsonb check (jsonb_typeof(left_out) = 'array'),
  sent_by text not null,
  sent_at timestamptz not null default now(),
  sealed_at timestamptz not null default now(),
  files jsonb not null default '[]'::jsonb check (jsonb_typeof(files) = 'array'),
  seal_sha256 text not null check (seal_sha256 ~ '^[0-9a-f]{64}$'),
  unique (chain_id, version)
);
create index appraisal_snapshots_property_idx on public.appraisal_snapshots (property_id);
alter table public.appraisal_snapshots enable row level security;
create policy appraisal_snapshots_agent_read on public.appraisal_snapshots for select using (public.is_agent());
revoke all on public.appraisal_snapshots from anon, authenticated;
grant select on public.appraisal_snapshots to authenticated;   -- live: select and maintain (PostgreSQL 17 only; 16 has no maintain)

CREATE OR REPLACE FUNCTION public.guard_appraisal_kept()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' then raise exception 'Records in % are kept', tg_table_name; end if;
  raise exception 'Records in % never change', tg_table_name;
end $function$;
revoke all on function public.guard_appraisal_kept() from public, anon, authenticated;
create trigger appraisal_snapshots_kept before delete or update on public.appraisal_snapshots for each row execute function public.guard_appraisal_kept();

