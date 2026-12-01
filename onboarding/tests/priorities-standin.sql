-- A local PostgreSQL stand-in for migration 050's rollback test (tests/priorities-rollback.js). NEVER run on the live project.
-- Run on the stand-in chain to 049 (tests/appraisal-send-standin.sql says how it is built, then 037 and 039 to 049), then this file,
-- then the rollback block. The chain has no LW0 tables, so this adds the parts of migration 028 that 050 reads and writes, copied from
-- onboarding/migrations/028_shared_records.sql (the question bank word for word: qa_questions with its first rows, qa_answers with its
-- check, unique key, Row Level Security and policies, and qa_mine), and the CRM tables 050 reads, cut down to the columns it reads:
-- crm_contacts (id, display_name), crm_contact_methods (contact_id, kind, value_norm) and person_links (contact_id, source, source_id,
-- property_id). Nothing here was read from or written to the live project: on live these come from 028 and its later migrations.
create table public.crm_contacts (id uuid primary key default gen_random_uuid(), display_name text not null default '');
create table public.crm_contact_methods (id uuid primary key default gen_random_uuid(), contact_id uuid not null references public.crm_contacts(id), kind text not null, value_norm text not null);
create table public.person_links (
  id uuid primary key default gen_random_uuid(),
  contact_id uuid not null references public.crm_contacts(id) on delete restrict,
  source text not null check (source in ('property_people', 'agreement_people', 'prelisting', 'offer_signer', 'lawyer_link', 'ql_listing', 'ql_seller_lead')),
  source_id uuid not null,
  property_id uuid references public.properties(id) on delete set null,
  unique (source, source_id)
);
create table public.qa_questions (
  key text primary key check (key ~ '^[a-z][a-z0-9_]{1,60}$'),
  text text not null,
  kind text not null default 'text' check (kind in ('text', 'choice', 'scale', 'list')),
  choices jsonb,
  grp text not null,
  position integer not null,
  vendor_visible boolean not null default true,
  active boolean not null default true,
  created_at timestamptz not null default now()
);
insert into public.qa_questions (key, text, kind, grp, position, vendor_visible) values
  ('reason_selling', 'What has you thinking about selling?', 'text', 'goals', 40, true),
  ('timing_when', 'Is there a date that matters, for example a move or a settlement elsewhere?', 'text', 'timing', 30, true),
  ('price_thoughts', 'What price do you have in mind, or what have you heard it might be worth?', 'text', 'price', 60, true),
  ('agent_choice_same_fee', 'If every agent charged exactly the same, who would you choose?', 'text', 'agents', 150, true),
  ('tim_notes', 'Tim''s notes', 'text', 'tim', 930, false),
  ('client_heart', 'Client heart: motivation, family, worries (only you see this)', 'text', 'first_visit', 250, false);
alter table public.qa_questions enable row level security;
create policy qa_q_read on public.qa_questions for select to authenticated using (true);
revoke insert, update, delete, truncate on public.qa_questions from anon, authenticated;
create table public.qa_answers (
  id uuid primary key default gen_random_uuid(),
  question_key text not null references public.qa_questions(key),
  property_id uuid references public.properties(id) on delete set null,
  contact_id uuid references public.crm_contacts(id) on delete set null,
  value jsonb not null,
  source text not null check (source in ('appointment_confirmation', 'first_visit', 'questionnaire', 'quiet_list_seller_form', 'quiet_list_listing', 'seller_profile', 'tim')),
  source_ref uuid,
  by_vendor boolean not null,
  answered_at timestamptz not null default now(),
  recorded_by text,
  unique (question_key, source, source_ref)
);
alter table public.qa_answers enable row level security;
revoke insert, update, delete, truncate on public.qa_answers from anon, authenticated;
grant select on public.qa_questions, public.qa_answers to authenticated;
create or replace function public.qa_mine(p_source text, p_ref uuid, p_contact uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and (
    (p_source = 'questionnaire' and exists (select 1 from public.prelistings pl where pl.id = p_ref and pl.status <> 'closed'
        and (pl.user_id = auth.uid() or lower(pl.contact_email) = lower(coalesce(auth.jwt()->>'email', '')))))
    or (p_contact is not null and coalesce(auth.jwt()->>'email', '') <> '' and exists (select 1 from public.crm_contact_methods m
        where m.contact_id = p_contact and m.kind = 'email' and m.value_norm = lower(auth.jwt()->>'email'))));
$$;
create policy qa_agent on public.qa_answers for select to authenticated using (public.is_agent());
create policy qa_vendor on public.qa_answers for select to authenticated
  using (by_vendor and exists (select 1 from public.qa_questions q where q.key = question_key and q.vendor_visible) and public.qa_mine(source, source_ref, contact_id));
