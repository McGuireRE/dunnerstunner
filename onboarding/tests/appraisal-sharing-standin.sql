-- A local PostgreSQL 16 stand-in for migration 092's rollback test (tests/appraisal-sharing-rollback.js). NEVER run on the live project.
-- Run after the appraisal chain to 074 (tests/appraisal-sharing-chain.sh builds it all, in order, on a database of its own). What 092 leans
-- on beyond that chain: the agency agreement's tables, triggers, Row Level Security and is_party (tests/pg-standin-agency.sql, live's
-- definitions), and the person records (028's functions word for word, taken from the migration by the chain script; the crm tables with
-- live's columns, defaults and keys that person_find and person_link read or write, as tests/lw0-standin-030.sql and leads-standin.sql).
-- Known differences: crm_contacts has only those columns; offer_settings is empty; the CRM triggers on property_people, prelistings and
-- lawyer_links (028) are left out, so the test files people itself with person_link.
do $$ begin if current_database() = 'postgres' then raise exception 'This file is for the local stand-in only'; end if; end $$;
create table if not exists public.lawyer_links (id uuid primary key default gen_random_uuid(), agreement_id uuid, lawyer_name text, firm text, email text, sent_at timestamptz);
create table if not exists public.offer_settings (agent_email text, agent_phone text);
alter table public.crm_contacts alter column display_name drop default,
  add column kind text not null default 'person', add column legal_name text, add column preferred_name text, add column organisation_name text, add column lead_source text,
  add column marketing_consent text not null default 'unknown', add column relationship text not null default 'contact' check (relationship in ('lead', 'contact', 'customer', 'client')),
  add column created_at timestamptz not null default now(), add column updated_at timestamptz not null default now(), add column archived_at timestamptz;
alter table public.crm_contact_methods add column value text, add column is_primary boolean not null default false, add column source text, add column created_at timestamptz not null default now(),
  add constraint crm_contact_methods_contact_id_kind_value_norm_key unique (contact_id, kind, value_norm);
alter table public.person_links add column if not exists role text, add column if not exists matched_by text not null default 'record', add column if not exists doubt text, add column if not exists doubt_contact_id uuid,
  add column if not exists resolved_at timestamptz, add column if not exists resolved_by text, add column if not exists created_at timestamptz not null default now(), add column if not exists updated_at timestamptz not null default now();
create table public.crm_property_links (id uuid primary key default gen_random_uuid(), contact_id uuid not null references public.crm_contacts(id) on delete cascade, property_id uuid not null references public.properties(id) on delete cascade,
  role text not null check (role = any (array['owner', 'vendor', 'purchaser', 'prospective_buyer', 'tenant', 'landlord', 'occupier', 'solicitor', 'broker', 'enquirer', 'open_home_attendee', 'neighbour', 'referrer', 'other', 'trustee', 'executor', 'contact'])),
  is_current boolean not null default true, started_on date, ended_on date, notes text, source text, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), unique (contact_id, property_id, role));
create table public.crm_relationships (id uuid primary key default gen_random_uuid(), from_contact_id uuid not null references public.crm_contacts(id) on delete cascade, to_contact_id uuid not null references public.crm_contacts(id) on delete cascade,
  relationship text not null, reciprocal text, notes text, started_on date, ended_on date, created_at timestamptz not null default now(), check (from_contact_id <> to_contact_id), unique (from_contact_id, to_contact_id, relationship));
