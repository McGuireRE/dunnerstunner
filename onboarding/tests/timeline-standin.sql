-- A local PostgreSQL stand-in addition for migration 073's rollback test (tests/timeline-rollback.js). LOCAL PostgreSQL ONLY, NEVER the
-- live project (live has all of this already). Chain: tests/contact-profiles-standin.sql says how the stand-in is built to 071, then
-- that file and 072, then this file, then the block.
-- 073 writes property_events (009, not in the chain) and, for a seller's comment, contact_messages through contact_send (038, not in the
-- chain). These are their LIVE definitions, read with SELECTs on pg_catalog and information_schema on 22 December 2026 (nothing was
-- written to the live project): every column, default, check, key and index, Row Level Security with the one agent read policy, the
-- grants that matter here, property_events' no_change() trigger, and contact_send word for word.
-- Build: psql -v ON_ERROR_STOP=1 -f this file.
create table if not exists public.property_events (
  id bigint generated always as identity primary key,
  property_id uuid not null references public.properties(id),
  agreement_id uuid references public.agreements(id),
  at timestamptz not null default now(),
  actor text not null,
  kind text not null,
  detail jsonb not null default '{}'::jsonb
);
create index if not exists property_events_property_idx on public.property_events (property_id, at desc);
alter table public.property_events enable row level security;
drop policy if exists pe_agent_read on public.property_events;
create policy pe_agent_read on public.property_events for select using (public.is_agent());
revoke all on public.property_events from anon, authenticated;
grant select on public.property_events to authenticated;
drop trigger if exists property_events_immutable on public.property_events;
create trigger property_events_immutable before update or delete on public.property_events for each row execute function public.no_change();

create table if not exists public.contact_messages (
  id uuid primary key default gen_random_uuid(),
  from_email text not null check (length(from_email) >= 3 and length(from_email) <= 254),
  name text not null check (length(btrim(name)) >= 1 and length(btrim(name)) <= 80),
  phone text not null default '' check (length(phone) <= 30),
  preferred text not null default 'email' check (preferred = any (array['call', 'text', 'email'])),
  message text not null check (length(btrim(message)) >= 1 and length(btrim(message)) <= 1000),
  appraisal_id uuid references public.appraisal_views(id) on delete set null,
  page text not null default '' check (length(page) <= 200),
  sent_at timestamptz not null default now(),
  emailed_at timestamptz,
  done_at timestamptz,
  done_by text
);
create index if not exists contact_messages_from_idx on public.contact_messages (lower(from_email), sent_at);
alter table public.contact_messages enable row level security;
drop policy if exists contact_messages_agent_read on public.contact_messages;
create policy contact_messages_agent_read on public.contact_messages for select to authenticated using (public.is_agent());
revoke all on public.contact_messages from anon, authenticated;
grant select on public.contact_messages to authenticated;

CREATE OR REPLACE FUNCTION public.contact_send(p_name text, p_phone text, p_message text, p_preferred text, p_appraisal uuid, p_page text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare me text := lower(coalesce(auth.jwt()->>'email', '')); rid uuid;
begin
  if me = '' then raise exception 'Sign in to send a message'; end if;
  if length(btrim(coalesce(p_name, ''))) not between 1 and 80 then raise exception 'Add your name (up to 80 letters)'; end if;
  if length(btrim(coalesce(p_message, ''))) not between 1 and 1000 then raise exception 'Write your message (up to 1,000 letters)'; end if;
  if coalesce(p_phone, '') <> '' and p_phone !~ '^\+?[0-9 ()-]{6,30}$' then raise exception 'That phone number does not look right'; end if;
  if coalesce(p_preferred, 'email') not in ('call', 'text', 'email') then raise exception 'Choose how Tim should reply'; end if;
  -- one sender at a time, so two messages sent at once can't both slip under the limit
  perform pg_advisory_xact_lock(hashtext('contact_send:' || me));
  if (select count(*) from public.contact_messages m where lower(m.from_email) = me and m.sent_at > now() - interval '24 hours') >= 5 then
    raise exception 'You have sent five messages today. Please call or text Tim instead';
  end if;
  insert into public.contact_messages (from_email, name, phone, preferred, message, appraisal_id, page)
    values (me, btrim(p_name), btrim(coalesce(p_phone, '')), coalesce(p_preferred, 'email'), btrim(p_message),
      case when p_appraisal is not null and exists (select 1 from public.appraisal_views v where v.id = p_appraisal) then p_appraisal end, left(coalesce(p_page, ''), 200))
    returning id into rid;
  return rid;
end $function$;
revoke all on function public.contact_send(text, text, text, text, uuid, text) from public, anon;
grant execute on function public.contact_send(text, text, text, text, uuid, text) to authenticated;
