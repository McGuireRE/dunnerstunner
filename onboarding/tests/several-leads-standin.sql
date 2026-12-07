-- A local PostgreSQL stand-in addition for migration 061's rollback test (tests/several-leads-rollback.js). NEVER run on the live project.
-- Run after the 060 chain (tests/leads-standin.sql says how it is built, then 058, 059, 060). Adds the two tag tables made straight on
-- live on 18 November and not in any migration file, at their live definitions read with SELECTs only on 8 December 2026: crm_tags and
-- crm_contact_tags (columns, keys, Row Level Security with one is_agent() policy for all commands).
create table public.crm_tags (
  id uuid not null default gen_random_uuid() primary key,
  name text not null unique,
  colour text,
  created_at timestamptz not null default now()
);
create table public.crm_contact_tags (
  contact_id uuid not null references public.crm_contacts(id) on delete cascade,
  tag_id uuid not null references public.crm_tags(id) on delete cascade,
  created_at timestamptz default now(),
  primary key (contact_id, tag_id)
);
create index crm_ct_tag_idx on public.crm_contact_tags (tag_id);
alter table public.crm_tags enable row level security;
alter table public.crm_contact_tags enable row level security;
create policy crm_tags_agent on public.crm_tags for all to authenticated using (public.is_agent());
create policy crm_contact_tags_agent on public.crm_contact_tags for all to authenticated using (public.is_agent());
