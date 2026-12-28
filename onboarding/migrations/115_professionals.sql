-- 115: Professionals: lawyers, agents and recommended trades (PROFESSIONALS-PLAN.md; Tim, 12:10pm NZDT 28 December 2026, "Yes, as recommended", and 12:34pm,
-- "1. None 2. Yes, high"). A holding number: 112 to 114 are other jobs'. NOT applied. Needs 081, 097, 099, 101 and 105 to 108
-- live, as they are. It goes on after 112 (double_plan) and 114 (search), and stops if either isn't there; 113 can go either side.
--
-- 1. professionals: what makes a person in crm_contacts a professional. One row a person, and exactly one of: a lawyer on the register (lawyers), an agent on
--    the register (licensees), or a recommended trade. The person's name, numbers, notes, picture and history stay where they are for everyone, on the one
--    record (072, 105, 106). The register's side stays in the directory (081) and is read live. A work email and a mobile also go onto the person as "found",
--    so that the portal's own matching knows them when they turn up on a file; those copies are noted (copied) and never beat what the register or the website
--    says now. A landline is not copied: a firm's people share one, and the check for doubles (097) would take them for each other.
--    A competing agent can never be starred: the table refuses it.
-- 2. A register lawyer or agent has no person until Tim stars them, adds a picture or writes a note: agent_professional_make then makes one, once,
--    however many taps, or says who they may already be (someone he archived too) and makes nothing until he answers. Nothing joins by itself, nobody
--    archived comes back by themselves, and "that's not them after all" takes the two apart again.
-- 3. licensee_details: an agent's work phone and email from their agency's own website, with the page, the day, and the office they were at then. If they
--    have moved since, they are shown as from the old one, never as current. What Tim types himself always wins. Only from a site in professional_sites whose
--    terms have been read and don't say no: anywhere else is refused.
-- 4. lawyer_area_ideas: a speciality read on a firm's website, waiting for his tick. A tick saves it through 081's agent_directory_correct, so it outlasts
--    every register refresh. One he turns down is kept, so it is never offered again.
-- 5. Joining two people: person_join_carry (099, 107's text) gains one line, professional_join, which every way of joining goes through. double_known and
--    double_plan (097; last 108, 103 or 112) gain a line each, put into the text that is there, whatever its last change, and it stops if it can't find its place.
--    One search bar (114) gains the same way: a professional with a profile is found as that person, once, by what they do, their firm, their phone or why he
--    recommends them, and not again as a register row; an agent with no profile is found by the number read for them or typed.
-- 6. A register refresh changes nothing here. A starred lawyer who has changed firm, or left the register, is marked until he taps that he has seen it.
-- Nothing here sends anything. No referral payments (Tim, "1. None"), and the DwellHub share is a later step: nothing here is for it.
-- Additive: four new tables; no stored row changes. Only professional_sites starts with rows: the sites whose terms say no.
--
-- LOCKS. agent_professional_make holds one advisory lock (public.professionals) from its first line, so two taps make one person. Everything else takes the
-- person first and then the professional's row, without waiting (professional_take: 8 tries, then "Busy, try again" with nothing kept). A join holds both people
-- FOR UPDATE before it comes here, so it never meets a half-made change. Proof: tests/professionals-race.js.
-- UNDO: the page first, then tests/professionals-undo.sql. The tables can stay: nothing else reads them.

set local lock_timeout = '5s';
do $x$ begin
  if to_regprocedure('public.directory_lawyers_read(boolean)') is null or to_regprocedure('public.double_known(text)') is null or to_regprocedure('public.contact_take(uuid,boolean,uuid[],uuid[],text,uuid[],uuid[])') is null then
    raise exception 'STOPPED: the directory (081), the check for doubles (097) and contact profiles (072) go live before this one'; end if;
  if to_regprocedure('public.agent_search(text,jsonb)') is null then raise exception 'STOPPED: one search bar (114) goes live before this one'; end if;
  if to_regprocedure('public.contact_card_public()') is null then raise exception 'STOPPED: the small bundle (112) goes live before this one: it wouldn''t go on after it'; end if;
  if (select md5(p.prosrc) from pg_proc p where p.oid = 'public.person_join_carry(uuid,uuid)'::regprocedure) <> '908ad2c9ade412cf5e93d2276f169340' then
    raise exception 'STOPPED: person_join_carry is not the function 115 was written from. Read it again and put 115''s marked line into it'; end if;
end $x$;

-- ═══════════════ the records ═══════════════
create table public.professionals (
  id uuid primary key default gen_random_uuid(),
  contact_id uuid not null unique references public.crm_contacts(id) on delete cascade,
  lawyer_id uuid unique references public.lawyers(id),
  licensee_id uuid unique references public.licensees(id),
  trades text[] not null default '{}' check (cardinality(trades) <= 30),
  starred_at timestamptz,
  position integer check (position between 1 and 100000),
  why text not null default '' check (length(why) <= 300),           -- his one line on them
  firm_seen uuid references public.law_firms(id),                     -- a starred lawyer: the firm they were at when he last looked,
  gone_seen timestamptz,                                              --   and the day they had left the register, if they had
  copied text[] not null default '{}',                                -- 'email:..' and 'mobile:..' put on the person from the register or the website
  made_key text unique check (made_key ~ '^[A-Za-z0-9_-]{8,64}$'),    -- the page's own key for one "Add", so a second tap finds the first
  created_at timestamptz not null default now(),
  created_by text not null default '' check (length(created_by) <= 254),
  updated_at timestamptz not null default now(),
  constraint professionals_one_kind check ((lawyer_id is not null)::int + (licensee_id is not null)::int + (cardinality(trades) > 0)::int = 1),
  constraint professionals_no_agent_star check (licensee_id is null or starred_at is null),
  constraint professionals_place check (position is null or starred_at is not null)
);
comment on table public.professionals is '115: a person who is a lawyer or agent on a register, or a recommended trade. The person is crm_contacts; the register''s side is lawyers or licensees.';
create table public.licensee_details (
  licensee_id uuid primary key references public.licensees(id),
  agency_id uuid references public.agencies(id),                      -- the office they were at when it was read
  phone text not null default '' check (length(phone) <= 60),
  email text not null default '' check (length(email) <= 254),
  page_url text not null default '' check (length(page_url) <= 500),
  read_on date,
  filed_at timestamptz,
  filed_by text not null default '' check (length(filed_by) <= 254),
  own_phone text check (length(own_phone) <= 60),                     -- what Tim typed; null: nothing; '': left blank by him
  own_email text check (length(own_email) <= 254),
  own_at timestamptz,
  own_by text check (length(own_by) <= 254)
);
comment on table public.licensee_details is '115: an agent''s work phone and email, from their agency''s own website or typed by Tim. Never from the REA register or Trade Me.';
create table public.lawyer_area_ideas (
  id uuid primary key default gen_random_uuid(),
  lawyer_id uuid not null references public.lawyers(id),
  area text not null check (length(area) between 1 and 100),
  area_key text generated always as (public.directory_fold(area)) stored,
  page_url text not null check (length(page_url) <= 500),
  read_on date not null,
  filed_at timestamptz not null default now(),
  filed_by text not null check (length(filed_by) <= 254),
  answer boolean,                                                      -- null: waiting; true: ticked; false: turned down
  added boolean not null default false,                                -- the tick put it on their list, so undoing the tick takes it off
  answered_at timestamptz,
  answered_by text check (length(answered_by) <= 254),
  unique (lawyer_id, area_key),
  check ((answer is null) = (answered_at is null))
);
comment on table public.lawyer_area_ideas is '115: a speciality read on a firm''s own website, until Tim ticks it or turns it down. One turned down is never offered again.';
create table public.professional_sites (
  host text primary key check (host ~ '^[a-z0-9-]+(\.[a-z0-9-]+)+$'),   -- and everything under it
  ok boolean not null,
  read_on date not null,
  note text not null default '' check (length(note) <= 300),
  set_by text not null default '' check (length(set_by) <= 254),
  set_at timestamptz not null default now()
);
comment on table public.professional_sites is '115: websites whose terms have been read, and whether they allow their people''s work details to be noted. Not here: not used.';
insert into public.professional_sites (host, ok, read_on, note) values
  ('trademe.co.nz', false, '2026-12-28', 'Terms bar taking data, by hand too'), ('trademe.nz', false, '2026-12-28', 'As trademe.co.nz'),
  ('rea.govt.nz', false, '2026-12-28', 'Real Estate Agents Act 2008, sections 64, 69 and 70: what the register may be searched for'),
  ('ljhooker.co.nz', false, '2026-12-28', 'Terms bar harvesting details about others'), ('ljhooker.com', false, '2026-12-28', 'As ljhooker.co.nz'), ('ljhooker.com.au', false, '2026-12-28', 'As ljhooker.co.nz'),
  ('propertybrokers.co.nz', false, '2026-12-28', 'Personal, non-commercial use only'), ('pb.co.nz', false, '2026-12-28', 'As propertybrokers.co.nz'),
  ('pggwre.co.nz', false, '2026-12-28', 'Terms bar collecting its contents, by hand too'), ('pggwrightson.co.nz', false, '2026-12-28', 'As pggwre.co.nz'),
  ('harcourts.net', false, '2026-12-28', 'Any use or copy of its contents needs their written permission'), ('harcourts.co.nz', false, '2026-12-28', 'As harcourts.net');
create index lawyer_area_ideas_waiting on public.lawyer_area_ideas (lawyer_id) where answer is null;

do $$ declare t text; begin
  foreach t in array array['professionals', 'licensee_details', 'lawyer_area_ideas', 'professional_sites'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.is_agent())', t || '_agent_read', t);
    execute format('revoke all on public.%I from public, anon, authenticated, service_role', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
end $$;

-- ═══════════════ small rules ═══════════════
create function public.professional_kind(w public.professionals) returns text language sql immutable set search_path = public as $$
  select case when w.lawyer_id is not null then 'lawyer' when w.licensee_id is not null then 'agent' when w.id is not null then 'trade' end
$$;
-- a list of trades tidied: blanks and repeats out (081's own way for a lawyer's areas)
create function public.professional_trades(p jsonb) returns text[] language plpgsql immutable set search_path = public as $$
declare t text[];
begin
  if coalesce(jsonb_typeof(p), 'null') not in ('array', 'null') then raise exception 'The trades must be a list'; end if;
  t := public.directory_areas(p);
  if cardinality(t) > 30 or exists (select 1 from unnest(t) x where length(x) > 80) then raise exception 'That list of trades is too long'; end if;
  return t;
end $$;
create function public.professional_lists(p_list jsonb, p_area text) returns boolean language sql immutable set search_path = public as $$
  select exists (select 1 from jsonb_array_elements_text(coalesce(p_list, '[]'::jsonb)) z(t) where public.directory_fold(z.t) = public.directory_fold(p_area))
$$;
-- the address of a page a detail was read from: only on a site whose terms have been read and allow it, and never one under a site that says no
create function public.professional_page_ok(p_url text) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(length(p_url) <= 500 and p_url ~* '^https?://[a-z0-9-]+(\.[a-z0-9-]+)+([/?#][^[:space:]<>"]*)?$' and (select bool_and(d.ok) from public.professional_sites d
    where x.h = d.host or right(x.h, length(d.host) + 1) = '.' || d.host), false)
    from (select lower(regexp_replace(regexp_replace(coalesce(p_url, ''), '^https?://', '', 'i'), '[/?#].*$', '')) h) x
$$;
create function public.agent_professional_site(p_host text, p_ok boolean, p_read_on date, p_note text) returns jsonb language plpgsql security definer set search_path = public as $$
declare h text := regexp_replace(regexp_replace(lower(btrim(coalesce(p_host, ''))), '^https?://', ''), '^www\.|[/?#].*$', '', 'g');
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if h !~ '^[a-z0-9-]+(\.[a-z0-9-]+)+$' or h ~ '^(ac|asn|co|com|cri|edu|geek|gen|gov|govt|health|id|iwi|kiwi|maori|mil|net|org|parliament|school)\.[a-z]{2}$' then raise exception 'That isn''t a website'; end if;
  if p_ok is null or p_read_on is null or p_read_on > (now() at time zone 'Pacific/Auckland')::date then raise exception 'Say whether its terms allow it, and the day they were read'; end if;
  if p_ok and h ~ '(^|\.)(trademe\.co\.nz|trademe\.nz|rea\.govt\.nz)$' then raise exception 'Not from Trade Me or the REA register'; end if;   -- settled with Tim, 28 December 2026
  if p_ok and btrim(coalesce(p_note, '')) = '' and exists (select 1 from public.professional_sites x where x.host = h and not x.ok) then raise exception 'It says no now. Say what has changed'; end if;
  insert into public.professional_sites as x (host, ok, read_on, note, set_by) values (h, p_ok, p_read_on, left(coalesce(p_note, ''), 300), left(coalesce(auth.jwt()->>'email', 'agent'), 254))
    on conflict (host) do update set ok = excluded.ok, read_on = excluded.read_on, note = excluded.note, set_by = excluded.set_by, set_at = now();
  return jsonb_build_object('host', h, 'ok', p_ok);
end $$;
-- a phone or email, unless it is one on the list of those closed; "" when it is
create function public.professional_open(p_value text, p_shut text[]) returns text language sql immutable set search_path = public as $$
  select case when coalesce(p_value, '') = '' or public.crm_norm_value(case when p_value like '%@%' then 'email' else 'phone' end, p_value) = any (coalesce(p_shut, '{}')) then '' else p_value end
$$;
-- somebody not to be contacted, or who has died: marked so, or with a stop of Outreach's (103) that holds. That one outlasts being archived, which writes
-- over the mark
create function public.professional_no(p_contact uuid, p_status text) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(p_status in ('do_not_contact', 'deceased'), false) or exists (select 1 from public.outreach_stops o where o.contact_id = p_contact and o.lifted_at is null)
$$;
-- every email and mobile that anybody on record opted out of, or that belongs to someone of professional_no; archived people too. A landline may be a whole firm's, so one person's no doesn't close it for the rest
create function public.professional_shut() returns text[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct m.value_norm), '{}') from public.crm_contact_methods m join public.crm_contacts c on c.id = m.contact_id
   where coalesce(m.value_norm, '') <> '' and (m.kind = 'email' or m.value_norm like '02%')
     and (m.opted_out_at is not null or public.professional_no(c.id, c.status))
$$;
create function public.professional_state(w public.professionals) returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('contact_id', w.contact_id, 'kind', public.professional_kind(w), 'lawyer_id', w.lawyer_id, 'licensee_id', w.licensee_id, 'trades', to_jsonb(w.trades), 'why', w.why,
    'starred', w.starred_at is not null, 'starred_at', w.starred_at, 'position', w.position, 'firm_seen', w.firm_seen, 'gone_seen', w.gone_seen, 'made_key', w.made_key, 'business', coalesce((select c.organisation_name from public.crm_contacts c where c.id = w.contact_id), ''))
$$;
-- how it was, with how it is now (null: no row), so that Undo takes back that one change and nothing done since
create function public.professional_before(p_was jsonb, p_contact uuid) returns jsonb language sql stable set search_path = public as $$
  select p_was || jsonb_build_object('now', (select public.professional_state(w) from public.professionals w where w.contact_id = p_contact))
$$;
-- what was said of somebody here already: a blank line or no star, from an Add with nothing in those boxes, says nothing
create function public.professional_said(o jsonb) returns jsonb language sql immutable set search_path = public as $$
  select o - 'trades' - 'business' - case when btrim(coalesce(o->>'why', '')) = '' then 'why' else '' end - case when coalesce(o->>'starred', '') <> 'true' then 'starred' else '' end
$$;
-- these people and their professional's rows, in that order, held without waiting
create function public.professional_take(p_contacts uuid[]) returns void language plpgsql set search_path = public as $$
begin
  for i in 1 .. 8 loop
    begin
      perform 1 from public.crm_contacts where id = any (p_contacts) order by id for no key update nowait;
      perform 1 from public.professionals where contact_id = any (p_contacts) order by contact_id for update nowait;
      return;
    exception when lock_not_available then
      if i = 8 then raise exception 'Busy, try again'; end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
end $$;

-- ═══════════════ reading ═══════════════
-- one row for everyone on either register now, everyone who has left it but has a profile here, and every trade. Someone archived off People is a register
-- row again, with archived (their record) and no way to reach them, until he brings them back. p_contact: only them.
--   phone, email   the way to reach them now: what Tim typed or was given first, then what the register or their agency's website says now, then a copy of
--                  it. Never one they opted out of, nor one closed for somebody else on record (professional_shut), and neither for "do not contact" or
--                  someone who has died (no_contact says so)
--   details        an agent's: { page, read_on, was_at }: was_at, the office the details are from, when they have moved since; old_phone and old_email then
--   moved          a starred lawyer: { was, now, gone } until he has seen it
--   ideas          specialities waiting for his tick, that they don't list themselves by now
create function public.professional_rows(p_contact uuid default null) returns setof jsonb
language sql stable security definer set search_path = public as $$
  with sh as materialized (select public.professional_shut() v),
  w0 as materialized (
    select x.*, c.archived_at is not null as away, public.contact_who(c) as nm, coalesce(btrim(c.organisation_name), '') as biz, public.professional_no(c.id, c.status) as dnc,
      sh.v || array(select m.value_norm from public.crm_contact_methods m where m.contact_id = c.id and (m.opted_out_at is not null or m.bounced_at is not null)) as shut,
      (select string_agg(m.value, ' ') from public.crm_contact_methods m where m.contact_id = c.id) as every
      from sh cross join public.professionals x join public.crm_contacts c on c.id = x.contact_id where p_contact is null or (c.id = p_contact and c.archived_at is null)),
  w as materialized (
    select x.*, (select m.value from public.crm_contact_methods m where m.contact_id = x.contact_id and m.kind in ('mobile', 'phone') and not m.value_norm = any (x.shut) and not ('mobile:' || m.value_norm = any (x.copied) and m.got = 'found') order by m.is_primary desc, m.kind, m.created_at, m.id limit 1) as ph,
      (select m.value from public.crm_contact_methods m where m.contact_id = x.contact_id and m.kind = 'email' and not m.value_norm = any (x.shut) and not ('email:' || m.value_norm = any (x.copied) and m.got = 'found') order by m.is_primary desc, m.created_at, m.id limit 1) as em
      from w0 x where not x.away),
  law as (
    select l.*, w.id as wid, w.contact_id, w.nm, w.starred_at, w.position, w.why, w.every, w.firm_seen, w.gone_seen, coalesce(w.dnc, false) as dnc, ar.contact_id as archived, coalesce(w.shut, sh.v) as shut, w.ph, w.em
      from sh cross join public.directory_lawyers_read(true) l left join w on w.lawyer_id = l.id left join w0 ar on ar.lawyer_id = l.id and ar.away
     where case when p_contact is null then l.gone_at is null or w.id is not null else w.id is not null end),
  ag as (
    select a.*, w.id as wid, w.contact_id, w.nm, w.why, w.every, coalesce(w.dnc, false) as dnc, ar.contact_id as archived, coalesce(w.shut, sh.v) as shut, w.ph, w.em, d.page_url, d.read_on, d.own_phone, d.own_email, d.phone as d_phone, d.email as d_email,
      d.read_on is not null and d.agency_id is distinct from a.agency_id as old, d.agency_id as d_agency
      from sh cross join public.directory_licensees_read(true) a left join w on w.licensee_id = a.id left join w0 ar on ar.licensee_id = a.id and ar.away left join public.licensee_details d on d.licensee_id = a.id
     where case when p_contact is null then a.gone_at is null or w.id is not null else w.id is not null end)
  select jsonb_build_object('key', 'l:' || l.id, 'kind', 'lawyer', 'lawyer_id', l.id, 'contact_id', l.contact_id, 'archived', l.archived, 'name', coalesce(l.nm, l.name), 'business', l.firm, 'areas', to_jsonb(l.areas), 'property', l.property,
      'section', l.property_section, 'accredited', l.accredited, 'trades', '[]'::jsonb, 'starred', l.starred_at is not null, 'position', l.position, 'why', coalesce(l.why, ''), 'no_contact', l.dnc,
      'phone', case when l.dnc or l.archived is not null then '' else coalesce(l.ph, nullif(public.professional_open(l.phone, l.shut), ''), public.professional_open(l.firm_phone, l.shut)) end,
      'email', case when l.dnc or l.archived is not null then '' else coalesce(l.em, public.professional_open(l.email, l.shut)) end,
      'address', coalesce(nullif(l.address, ''), l.firm_address), 'gone', l.gone_at is not null, 'last_seen', l.last_seen, 'source', l.source,
      'moved', case when l.starred_at is not null and (l.firm_seen is distinct from l.firm_id or (l.gone_at is not null and l.gone_at is distinct from l.gone_seen)) then
        jsonb_build_object('was', coalesce((select public.directory_shown('firm', f.id, public.directory_raw(f))->'v'->>'name' from public.law_firms f where f.id = l.firm_seen), ''), 'now', l.firm, 'gone', l.gone_at is not null) end,
      'ideas', (select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'area', i.area, 'page', i.page_url, 'read_on', i.read_on) order by i.area_key), '[]'::jsonb) from public.lawyer_area_ideas i where i.lawyer_id = l.id and i.answer is null
         and not exists (select 1 from unnest(l.areas) z(t) where public.directory_fold(z.t) = i.area_key)),
      'find', concat_ws(' ', l.name, case when l.archived is null then concat_ws(' ', l.phone, l.email) end, l.firm_phone, l.every, l.why))
    from law l
  union all
  select jsonb_build_object('key', 'a:' || a.id, 'kind', 'agent', 'licensee_id', a.id, 'contact_id', a.contact_id, 'archived', a.archived, 'name', coalesce(a.nm, a.name), 'business', a.agency, 'agency', a.agency, 'office', a.office, 'own', a.own,
      'areas', '[]'::jsonb, 'property', false, 'trades', '[]'::jsonb, 'starred', false, 'position', null, 'why', coalesce(a.why, ''), 'no_contact', a.dnc,
      'phone', case when a.dnc or a.archived is not null then '' when a.own_phone is not null then public.professional_open(a.own_phone, a.shut) else coalesce(a.ph, case when not a.old then public.professional_open(a.d_phone, a.shut) end, '') end,
      'email', case when a.dnc or a.archived is not null then '' when a.own_email is not null then public.professional_open(a.own_email, a.shut) else coalesce(a.em, case when not a.old then public.professional_open(a.d_email, a.shut) end, '') end,
      'details', case when a.read_on is not null then jsonb_build_object('page', a.page_url, 'read_on', a.read_on) || case when a.old then jsonb_build_object('was_at', coalesce((select btrim(concat_ws(', ',
          public.directory_shown('agency', g.id, public.directory_raw(g))->'v'->>'agency', nullif(public.directory_shown('agency', g.id, public.directory_raw(g))->'v'->>'office', ''))) from public.agencies g where g.id = a.d_agency), 'another agency'))
          || case when a.dnc or a.archived is not null then '{}'::jsonb else jsonb_build_object('old_phone', public.professional_open(a.d_phone, a.shut), 'old_email', public.professional_open(a.d_email, a.shut)) end else '{}'::jsonb end end,
      'typed', a.own_phone is not null or a.own_email is not null, 'licence', a.licence_number, 'gone', a.gone_at is not null, 'last_seen', a.last_seen, 'source', a.source,
      'find', concat_ws(' ', a.name, a.office, case when a.archived is null then concat_ws(' ', a.own_phone, a.own_email, a.d_phone, a.d_email) end, a.every, a.why))
    from ag a
  union all
  select jsonb_build_object('key', 'p:' || w.contact_id, 'kind', 'trade', 'contact_id', w.contact_id, 'archived', null, 'name', w.nm, 'business', w.biz, 'areas', '[]'::jsonb, 'property', false, 'trades', to_jsonb(w.trades),
      'starred', w.starred_at is not null, 'position', w.position, 'why', w.why, 'no_contact', w.dnc, 'phone', case when w.dnc then '' else coalesce(w.ph, '') end, 'email', case when w.dnc then '' else coalesce(w.em, '') end,
      'gone', false, 'find', concat_ws(' ', w.every, w.why))
    from w where cardinality(w.trades) > 0
$$;
-- a number that asked the texts to stop (071): the page offers no Text for it
create function public.professional_no_text(p_phone text) returns boolean language sql stable security definer set search_path = public as $$
  select case when public.crm_norm_value('mobile', p_phone) like '02%' then public.text_stopped(public.report_text_e164(p_phone)) else false end
$$;
create function public.agent_professionals() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return jsonb_build_object('rows', (select coalesce(jsonb_agg(r || jsonb_build_object('no_text', public.professional_no_text(r->>'phone')) order by r->>'name', r->>'key'), '[]'::jsonb) from public.professional_rows() r),
    'trades', (select coalesce(jsonb_agg(jsonb_build_object('item', t.item, 'hidden', t.hidden) order by t.id), '[]'::jsonb) from public.tap_list_extras t where t.list = 'trades' and t.archived_at is null),
    'read', (select coalesce(jsonb_object_agg(q.list, q.d), '{}'::jsonb) from (select d.list, max(d.gathered_on) d from public.directory_runs d group by d.list) q));
end $$;
-- one person's: null when they are not a professional
create function public.agent_professional(p_contact uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_contact is null then return null; end if;
  return (select r || jsonb_build_object('no_text', public.professional_no_text(r->>'phone')) from public.professional_rows(p_contact) r limit 1);
end $$;

-- ═══════════════ making a profile ═══════════════
-- who among the people on record they may already be: the same email, the same number (a trade, or a mobile), or a name that fits. Never someone who is
-- another lawyer or agent on a register now. Someone he archived is shown as archived, to bring back first
create function public.professional_maybe(p_kind text, p_name text, p_business text, p_email text, p_phone text) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'name', q.nm, 'business', q.biz, 'relationship', q.relationship, 'why', q.why, 'here', q.here, 'archived', q.away) order by q.away, q.rank, lower(q.nm), q.id), '[]'::jsonb) from (
    select z.*, case z.rank when 1 then 'Same email' when 2 then 'Same number' when 3 then 'Same name' else 'Same business' end as why from (
      select c.id, public.contact_who(c) nm, coalesce(btrim(c.organisation_name), '') biz, c.relationship, exists (select 1 from public.professionals w where w.contact_id = c.id) as here, c.archived_at is not null as away,
        case when coalesce(p_email, '') <> '' and exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.kind = 'email' and m.value_norm = lower(btrim(p_email))) then 1
             when coalesce(p_phone, '') <> '' and exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.kind in ('mobile', 'phone') and m.value_norm = public.crm_norm_value('phone', p_phone)) then 2
             when coalesce(p_name, '') <> '' and exists (select 1 from unnest(array[c.display_name, c.legal_name, c.preferred_name]) n(t) where btrim(coalesce(n.t, '')) <> '' and public.directory_name_fits(public.directory_fold(n.t), public.directory_fold(p_name))) then 3
             when coalesce(p_business, '') <> '' and public.directory_fold(p_business) in (public.directory_fold(nullif(btrim(c.organisation_name), '')), public.directory_fold(nullif(btrim(c.display_name), ''))) then 4 end as rank
        from public.crm_contacts c
       where (c.archived_at is null or c.archived_by is not null)   -- 061: no archived_by, joined to somebody else
         and not exists (select 1 from public.professionals w left join public.lawyers l on l.id = w.lawyer_id left join public.licensees g on g.id = w.licensee_id where w.contact_id = c.id
               and case when p_kind = 'trade' then w.lawyer_id is not null or w.licensee_id is not null else (l.id is not null and l.gone_at is null) or (g.id is not null and g.gone_at is null) or cardinality(w.trades) > 0 end)) z
     where z.rank is not null order by z.away, z.rank, lower(z.nm), z.id limit 5) q
$$;

-- (internal) what he set on one professional, their person and row held already: { starred, position, why, trades, business, seen }
create function public.professional_put(p_contact uuid, p jsonb) returns void language plpgsql security definer set search_path = public as $$
declare w public.professionals; k text; b boolean; fid uuid; gone timestamptz; t text[];
begin
  select * into w from public.professionals where contact_id = p_contact;
  if w.id is null then raise exception 'They are not in Professionals'; end if;
  k := public.professional_kind(w);
  if k = 'lawyer' then select l.firm_id, l.gone_at into fid, gone from public.lawyers l where l.id = w.lawyer_id; end if;
  if p ? 'why' then w.why := public.lead_text(p, 'why', 300); end if;
  if p ? 'trades' then
    if k <> 'trade' then raise exception 'Their work comes from the register'; end if;
    t := public.professional_trades(p->'trades'); if cardinality(t) = 0 then raise exception 'Choose at least one, or take them off Professionals'; end if; w.trades := t;
  end if;
  if p ? 'business' then
    if k <> 'trade' then raise exception 'Where they work comes from the register'; end if;
    update public.crm_contacts set organisation_name = nullif(public.lead_text(p, 'business', 200), '') where id = p_contact and coalesce(organisation_name, '') <> public.lead_text(p, 'business', 200);
  end if;
  if p ? 'starred' then
    b := public.contact_bool(p, 'starred'); if b is null then raise exception 'Say whether they are starred'; end if;
    if b and k = 'agent' then raise exception 'An agent can''t be a recommendation'; end if;
    if b and w.starred_at is null then w.starred_at := now(); w.position := null; w.firm_seen := fid; w.gone_seen := gone; end if;
    if not b then w.starred_at := null; w.position := null; end if;
  end if;
  if p ? 'position' and w.starred_at is not null then
    if coalesce(p->>'position', '') !~ '^([1-9][0-9]{0,4})?$' then raise exception 'That isn''t a place in the list'; end if;
    w.position := nullif(p->>'position', '')::integer;
  end if;
  if coalesce(public.contact_bool(p, 'seen'), false) then w.firm_seen := fid; w.gone_seen := gone; end if;
  update public.professionals x set why = w.why, trades = w.trades, starred_at = w.starred_at, position = w.position, firm_seen = w.firm_seen, gone_seen = w.gone_seen, updated_at = now()
   where x.id = w.id and (x.why, x.trades, x.starred_at, x.position, x.firm_seen, x.gone_seen) is distinct from (w.why, w.trades, w.starred_at, w.position, w.firm_seen, w.gone_seen);
end $$;

-- a register entry that has gone and the new one for the same person: what he corrected or typed on the old one, his ticks and the ones he turned down go with
-- them, wherever he has said nothing on the new one. Gives what it did, for professional_ungrow
create function public.professional_regrow(p_kind text, p_old uuid, p_new uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare c record; oraw jsonb; nraw jsonb; cur jsonb; v jsonb; f jsonb := '[]'::jsonb; moved jsonb; told jsonb; d public.licensee_details; x public.licensee_details;
begin
  if p_old is null or p_new is null or p_old = p_new then return null; end if;
  perform pg_advisory_xact_lock(hashtext('public.directory'));
  if p_kind = 'lawyer' then
    oraw := public.directory_record('lawyer', p_old)->'raw'; nraw := public.directory_record('lawyer', p_new)->'raw';
    for c in select y.field, y.value from public.directory_corrections y where y.kind = 'lawyer' and y.record_id = p_old and y.cleared_at is null order by y.field loop
      cur := (select y.value from public.directory_corrections y where y.kind = 'lawyer' and y.record_id = p_new and y.field = c.field and y.cleared_at is null);
      if c.field = 'areas' then   -- his list, and what the new entry lists, without any he had taken off either
        v := to_jsonb(public.directory_areas((select coalesce(jsonb_agg(z.t), '[]'::jsonb) from (
            select t from jsonb_array_elements_text(c.value) t where cur is null or public.professional_lists(cur, t) or not public.professional_lists(nraw->'areas', t)
            union all select t from jsonb_array_elements_text(coalesce(cur, nraw->'areas')) t where cur is not null or public.professional_lists(c.value, t) or not public.professional_lists(oraw->'areas', t)) z)));
      else v := coalesce(cur, c.value); end if;
      if v is distinct from coalesce(cur, nraw->c.field) then
        perform public.agent_directory_correct('lawyer', p_new, c.field, v);
        f := f || jsonb_build_object('field', c.field, 'was', cur, 'now', v); end if;
    end loop;
    -- one waiting on the new entry that he had answered on the old: answered
    with u as (update public.lawyer_area_ideas n set answer = o.answer, answered_at = o.answered_at, answered_by = o.answered_by from public.lawyer_area_ideas o
        where o.lawyer_id = p_old and n.lawyer_id = p_new and n.area_key = o.area_key and n.answer is null and o.answer is not null returning n.id) select coalesce(jsonb_agg(u.id), '[]'::jsonb) into told from u;
    select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'added', i.added)), '[]'::jsonb) into moved from public.lawyer_area_ideas i
     where i.lawyer_id = p_old and not exists (select 1 from public.lawyer_area_ideas z where z.lawyer_id = p_new and z.area_key = i.area_key);
    update public.lawyer_area_ideas i set lawyer_id = p_new, added = i.added and not public.professional_lists(nraw->'areas', i.area) where i.id in (select (m->>'id')::uuid from jsonb_array_elements(moved) m);
    return jsonb_build_object('fields', f, 'told', told, 'ideas', moved);
  end if;
  select * into d from public.licensee_details y where y.licensee_id = p_old; if d.own_at is null then return '{}'::jsonb; end if;
  select * into x from public.licensee_details y where y.licensee_id = p_new;
  insert into public.licensee_details as y (licensee_id, own_phone, own_email, own_at, own_by) values (p_new, d.own_phone, d.own_email, d.own_at, d.own_by)
    on conflict (licensee_id) do update set own_phone = coalesce(y.own_phone, excluded.own_phone), own_email = coalesce(y.own_email, excluded.own_email), own_at = coalesce(y.own_at, excluded.own_at), own_by = coalesce(y.own_by, excluded.own_by);
  return jsonb_build_object('typed', jsonb_build_object('was', jsonb_build_array(x.own_phone, x.own_email), 'now', jsonb_build_array(coalesce(x.own_phone, d.own_phone), coalesce(x.own_email, d.own_email))));
end $$;
-- and back, for Undo: only what is still as it left it
create function public.professional_ungrow(p_kind text, p_old uuid, p_new uuid, g jsonb) returns void language plpgsql security definer set search_path = public as $$
declare e jsonb; cur jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('public.directory'));
  if p_kind = 'lawyer' then
    for e in select * from jsonb_array_elements(coalesce(g->'fields', '[]'::jsonb)) loop
      cur := public.directory_shown('lawyer', p_new, public.directory_record('lawyer', p_new)->'raw');
      if cur->'v'->(e->>'field') is distinct from e->'now' then continue; end if;
      if jsonb_typeof(e->'was') <> 'null' then perform public.agent_directory_correct('lawyer', p_new, e->>'field', e->'was');
      elsif cur->'c' ? (e->>'field') then perform public.agent_directory_uncorrect('lawyer', p_new, e->>'field'); end if;
    end loop;
    update public.lawyer_area_ideas i set answer = null, answered_at = null, answered_by = null, added = false where i.lawyer_id = p_new and not i.added and i.id in (select t::uuid from jsonb_array_elements_text(coalesce(g->'told', '[]'::jsonb)) t);
    update public.lawyer_area_ideas i set lawyer_id = p_old, added = i.answer is true and (m.x->>'added')::boolean from jsonb_array_elements(coalesce(g->'ideas', '[]'::jsonb)) m(x)
     where i.id = (m.x->>'id')::uuid and i.lawyer_id = p_new and not exists (select 1 from public.lawyer_area_ideas z where z.lawyer_id = p_old and z.area_key = i.area_key);
  elsif g ? 'typed' then
    update public.licensee_details y set own_phone = g->'typed'->'was'->>0, own_email = g->'typed'->'was'->>1, own_at = case when g->'typed'->'was' <> '[null, null]' then y.own_at end, own_by = case when g->'typed'->'was' <> '[null, null]' then y.own_by end
     where y.licensee_id = p_new and jsonb_build_array(y.own_phone, y.own_email) = g->'typed'->'now';
  end if;
end $$;

-- One person for a register lawyer or agent (p_register), or a trade (none). p:
--   contact    the person he says they are; fresh: true, he says none of those shown is them. Neither, and somebody fits: { state: 'ask', maybe: [..] },
--              and nothing is made
--   starred, why (and position, to undo). For someone here already, a blank line or no star changes nothing
--   a trade:   name, business, phone, email, website, trades, key (the page's own, so a second tap finds the first)
-- Gives { state: 'made' | 'there', contact_id, row }, or { state: 'archived', contact_id, name }: he archived them, so he brings them back first
-- (agent_person_restore) and nothing is changed. 'there' has before too, for agent_professional_save's undo.
-- back: true (from an Undo): one who has left the register since can be put back.
create function public.agent_professional_make(p_kind text, p_register uuid, p jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare o jsonb := case when jsonb_typeof(p) = 'object' then p else '{}'::jsonb end; nm text; biz text := ''; em text := ''; ph text := ''; web text := ''; ky text; wh text; ond date; tr text[] := '{}'; gone boolean := false;
  cid uuid; c public.crm_contacts; w public.professionals; l record; a record; d public.licensee_details; may jsonb; fid uuid; shut text[]; cp text[] := '{}'; st text := 'made'; b jsonb; grown jsonb; em0 text; ph0 text; who text := left(coalesce(auth.jwt()->>'email', 'agent'), 254); held uuid;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_kind is null or p_kind not in ('lawyer', 'agent', 'trade') then raise exception 'Say whether they are a lawyer, an agent or a trade'; end if;
  perform pg_advisory_xact_lock(hashtext('public.professionals'));
  if p_kind = 'lawyer' then
    select x.* into l from public.directory_lawyers_read(true) x where x.id = p_register;
    if l.id is null then raise exception 'That lawyer isn''t in the directory'; end if;
    nm := l.name; em := l.email; ph := l.phone; gone := l.gone_at is not null; wh := 'Law Society register'; ond := l.last_seen; fid := l.firm_id;
    select * into w from public.professionals where lawyer_id = p_register;
  elsif p_kind = 'agent' then
    select x.* into a from public.directory_licensees_read(true) x where x.id = p_register;
    if a.id is null then raise exception 'That agent isn''t in the directory'; end if;
    if coalesce(public.contact_bool(o, 'starred'), false) then raise exception 'An agent can''t be a recommendation'; end if;
    select * into d from public.licensee_details x where x.licensee_id = p_register;
    nm := a.name; gone := a.gone_at is not null; wh := left(coalesce(nullif(a.agency, ''), 'Their agency') || '''s website', 200); ond := d.read_on;
    if d.read_on is not null and d.agency_id is not distinct from a.agency_id then em := d.email; ph := d.phone; end if;
    select * into w from public.professionals where licensee_id = p_register;
  else
    if p_register is not null then raise exception 'A trade isn''t on a register'; end if;
    nm := public.lead_text(o, 'name', 200); biz := public.lead_text(o, 'business', 200); em := lower(public.lead_text(o, 'email', 254)); ph := public.lead_text(o, 'phone', 60); web := public.lead_text(o, 'website', 300);
    tr := public.professional_trades(o->'trades'); ky := nullif(o->>'key', '');
    if ky !~ '^[A-Za-z0-9_-]{8,64}$' then raise exception 'That key isn''t one of the page''s'; end if;
    if ky is not null then select * into w from public.professionals where made_key = ky; end if;
    if w.id is null and cardinality(tr) = 0 then raise exception 'Choose what they do'; end if;
  end if;

  -- here already: the same person
  if w.id is not null then
    perform public.professional_take(array[w.contact_id]);
    select * into w from public.professionals where id = w.id;   -- read again once held: a join may have just moved it
    select * into c from public.crm_contacts where id = w.contact_id;
    if w.id is null then raise exception 'Busy, try again'; end if;
    if c.archived_at is not null then return jsonb_build_object('state', 'archived', 'contact_id', c.id, 'name', public.contact_who(c)); end if;
    b := public.professional_state(w);
    if p_kind <> 'trade' then perform public.professional_put(c.id, public.professional_said(o)); end if;
    return jsonb_build_object('state', 'there', 'contact_id', c.id, 'before', public.professional_before(b, c.id), 'row', public.agent_professional(c.id));
  end if;
  if gone and not (coalesce(public.contact_bool(o, 'back'), false) and coalesce(o->>'contact', '') <> '') then raise exception 'They are no longer on the register, so there is nothing to add'; end if;
  -- a landline is a whole firm's, so for a lawyer or an agent only a mobile counts, for matching and for keeping
  if p_kind <> 'trade' and public.crm_norm_value('mobile', ph) not like '02%' then ph := ''; end if;
  if em <> '' and not public.directory_email_ok(em) then if p_kind = 'trade' then raise exception 'Check the email address'; end if; em := ''; end if;
  em := lower(em); em0 := em; ph0 := ph;   -- as the register has them, to ask who they may be: somebody who said no is somebody to ask about
  if p_kind <> 'trade' then shut := public.professional_shut(); em := public.professional_open(em, shut); ph := public.professional_open(ph, shut); end if;   -- closed for somebody on record: never put on anyone
  if ph <> '' and ph !~ '[0-9]' then raise exception 'That doesn''t look like a phone number'; end if;

  if coalesce(o->>'contact', '') <> '' then
    begin cid := (o->>'contact')::uuid; exception when others then raise exception 'Person not found'; end;
    perform public.contact_take(cid, false, '{}'::uuid[], '{}'::uuid[], case when em0 <> '' then 'lw0-person:' || em0 end);
    perform public.professional_take(array[cid]);
    select * into c from public.crm_contacts where id = cid;
    if c.id is null then raise exception 'Person not found'; end if;
    if c.archived_at is not null then raise exception 'You archived %. Bring them back first', public.contact_who(c); end if;
    select * into w from public.professionals where contact_id = cid;
    if w.id is not null then
      b := public.professional_state(w); o := public.professional_said(o);
      -- the row their old register entry left behind is theirs again; anything else is somebody he should look at first
      if p_kind = 'trade' and cardinality(w.trades) > 0 then
        update public.professionals set trades = public.professional_trades(to_jsonb(w.trades || tr)), updated_at = now() where id = w.id; st := 'there';
      elsif p_kind <> 'trade' and (exists (select 1 from public.lawyers x where x.id = w.lawyer_id and x.gone_at is not null) or exists (select 1 from public.licensees x where x.id = w.licensee_id and x.gone_at is not null)) then
        update public.professionals set lawyer_id = case when p_kind = 'lawyer' then p_register end, licensee_id = case when p_kind = 'agent' then p_register end,
          starred_at = case when p_kind = 'lawyer' then starred_at end, position = case when p_kind = 'lawyer' then position end, firm_seen = fid, gone_seen = null, updated_at = now() where id = w.id; st := 'there';
        if (w.lawyer_id is not null) = (p_kind = 'lawyer') then grown := public.professional_regrow(p_kind, coalesce(w.lawyer_id, w.licensee_id), p_register); end if;
      else raise exception '% is already here as %', public.contact_who(c), case public.professional_kind(w) when 'lawyer' then 'a lawyer on the register' when 'agent' then 'an agent on the register' else 'a recommended trade. Take them off Trades first' end; end if;
    end if;
  else
    if nm = '' and biz = '' then raise exception 'Add their name, or their business'; end if;
    if em0 <> '' then perform pg_advisory_xact_lock(hashtext('lw0-person:' || em0)); end if;   -- person_find's own lock for that email; no row is held yet
    if not coalesce(public.contact_bool(o, 'fresh'), false) then
      may := public.professional_maybe(p_kind, nm, biz, em0, ph0);
      if jsonb_array_length(may) > 0 then return jsonb_build_object('state', 'ask', 'maybe', may); end if;
    end if;
    insert into public.crm_contacts (kind, display_name, organisation_name, lead_source, marketing_consent)
      values (case when nm = '' then 'company' else 'person' end, coalesce(nullif(nm, ''), biz), nullif(biz, ''), 'professional', 'unknown') returning id into cid;
  end if;
  if w.id is null then
    insert into public.professionals (contact_id, lawyer_id, licensee_id, trades, firm_seen, made_key, created_by)
      values (cid, case when p_kind = 'lawyer' then p_register end, case when p_kind = 'agent' then p_register end, tr, fid, ky, who);
  end if;

  -- the ways to reach them, as found on the register or given to him. An email on somebody else's record stays there: said for a trade; for a register
  -- row, it still shows from the register
  if em <> '' then
    held := public.contact_email_holder(cid, em);
    if held is not null and p_kind = 'trade' then perform public.contact_email_other(cid, em); end if;
    if held is null then
      if p_kind <> 'trade' and not exists (select 1 from public.crm_contact_methods m where m.contact_id = cid and m.kind = 'email' and m.value_norm = em) then cp := cp || ('email:' || em); end if;
      perform public.lead_method(cid, 'email', em, 'Work', case when p_kind = 'trade' then 'given' else 'found' end, wh, ond);
    end if;
  end if;
  if ph <> '' then
    if p_kind <> 'trade' and not exists (select 1 from public.crm_contact_methods m where m.contact_id = cid and m.kind in ('mobile', 'phone') and m.value_norm = public.crm_norm_value('mobile', ph)) then cp := cp || ('mobile:' || public.crm_norm_value('mobile', ph)); end if;
    perform public.lead_method(cid, 'phone', ph, 'Work', case when p_kind = 'trade' then 'given' else 'found' end, wh, ond);
  end if;
  if cardinality(cp) > 0 then update public.professionals set copied = copied || cp where contact_id = cid; end if;
  if web <> '' then perform public.lead_method(cid, 'website', web, null, 'given', null, null); end if;
  if p_kind = 'trade' and biz <> '' then update public.crm_contacts set organisation_name = biz where id = cid and coalesce(btrim(organisation_name), '') = ''; end if;
  perform public.professional_put(cid, o - 'trades' - 'business');
  return jsonb_build_object('state', st, 'contact_id', cid, 'row', public.agent_professional(cid)) || case when b is not null then jsonb_build_object('before', public.professional_before(b, cid) || jsonb_build_object('grown', grown, 'copied', to_jsonb(cp))) else '{}'::jsonb end;
end $$;

-- ═══════════════ what he sets ═══════════════
-- the copies put on a person from the register or a website, off again, each kept as a change with its own Undo; never one he was given, nor one opted out of
create function public.professional_uncopy(p_contact uuid, p_copied text[]) returns void language plpgsql security definer set search_path = public as $$
declare m record;
begin
  for m in select x.id from public.crm_contact_methods x where x.contact_id = p_contact and x.got = 'found' and x.opted_out_at is null and x.kind || ':' || x.value_norm = any (p_copied) loop
    perform public.agent_contact_method(p_contact, jsonb_build_object('remove', true, 'id', m.id)); end loop;
end $$;
-- p as professional_put; or
--   { off: true }    a trade leaves Professionals and stays in People; a lawyer or agent only loses their star and his line
--   { apart: true }  this person is not that lawyer or agent after all: the register entry is on its own again, and the work email and mobile that came from
--                    it go from the person (each kept as a change, with its own Undo); everything else of theirs stays
--   { undo: before } what that one change changed goes back to how it was, from what it gave back as before. Refused when any of that has been changed again
--                    since; anything else changed since stays
create function public.agent_professional_save(p_contact uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare w public.professionals; b jsonb; u jsonb := p->'undo'; n jsonb := p->'undo'->'now'; k text; r uuid; f text; no_ text := 'That can''t be undone now: something else has changed'; q jsonb := '{}'::jsonb; cp text[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  if p ? 'undo' and (jsonb_typeof(u) is distinct from 'object' or u->>'contact_id' is distinct from p_contact::text) then raise exception 'That can''t be undone'; end if;
  if u is not null then perform pg_advisory_xact_lock(hashtext('public.professionals')); end if;   -- it may have to make the row again: agent_professional_make's lock, first as there
  perform public.professional_take(array[p_contact]);
  if not exists (select 1 from public.crm_contacts c where c.id = p_contact and c.archived_at is null) then raise exception 'Person not found'; end if;
  select * into w from public.professionals where contact_id = p_contact;
  if u is not null then
    k := u->>'kind'; r := coalesce(u->>'lawyer_id', u->>'licensee_id')::uuid;
    if k is distinct from (case when u->>'lawyer_id' is not null then 'lawyer' when u->>'licensee_id' is not null then 'agent' else 'trade' end) then raise exception 'That can''t be undone'; end if;
    if (w.id is null) <> (coalesce(jsonb_typeof(n), 'null') = 'null') then raise exception '%', no_; end if;
    if w.id is null then   -- it was taken off, or apart: the row again, all of it
      perform public.agent_professional_make(k, r, jsonb_build_object('contact', p_contact, 'trades', u->'trades', 'key', u->>'made_key', 'back', true));
      select * into w from public.professionals where contact_id = p_contact; b := null;
      n := public.professional_state(w) || jsonb_build_object('starred_at', 'x', 'position', 'x', 'firm_seen', 'x', 'why', 'x', 'trades', 'x');
    else
      b := public.professional_state(w);
      foreach f in array array['kind', 'lawyer_id', 'licensee_id', 'why', 'trades', 'business', 'starred_at', 'position', 'firm_seen', 'gone_seen'] loop
        if (u->f is distinct from n->f or f in ('kind', 'lawyer_id', 'licensee_id')) and b->f is distinct from n->f then raise exception '%', no_; end if; end loop;
    end if;
    if (u->'lawyer_id', u->'licensee_id') is distinct from (n->'lawyer_id', n->'licensee_id') then   -- "yes, them", taken back: their old register entry again
      if k = 'trade' or n->>'kind' = 'trade' or exists (select 1 from public.professionals x where x.id <> w.id and (x.lawyer_id = r or x.licensee_id = r)) then raise exception '%', no_; end if;
      update public.professionals set lawyer_id = (u->>'lawyer_id')::uuid, licensee_id = (u->>'licensee_id')::uuid, starred_at = null, position = null, updated_at = now() where id = w.id;
      if k = n->>'kind' and jsonb_typeof(u->'grown') = 'object' then perform public.professional_ungrow(k, r, coalesce(n->>'lawyer_id', n->>'licensee_id')::uuid, u->'grown'); end if;
      cp := array(select jsonb_array_elements_text(case when jsonb_typeof(u->'copied') = 'array' then u->'copied' else '[]'::jsonb end)); cp := array(select x from unnest(cp) x where x = any (w.copied));
      perform public.professional_uncopy(p_contact, cp);
      update public.professionals set copied = array(select x from unnest(copied) x where not x = any (cp)) where id = w.id;
      n := n || jsonb_build_object('starred_at', 'x');
    end if;
    foreach f in array array['why', 'trades', 'business'] loop
      if u->f is distinct from n->f and (f = 'why' or k = 'trade') then q := q || jsonb_build_object(f, u->f); end if; end loop;
    if q <> '{}'::jsonb then perform public.professional_put(p_contact, q); end if;
    if (u->'starred_at', u->'position', u->'firm_seen', u->'gone_seen') is distinct from (n->'starred_at', n->'position', n->'firm_seen', n->'gone_seen') then
      update public.professionals set starred_at = (u->>'starred_at')::timestamptz, position = case when u->>'starred_at' is not null then case when u->'position' is distinct from n->'position' then (u->>'position')::integer else position end end,
        firm_seen = (u->>'firm_seen')::uuid, gone_seen = (u->>'gone_seen')::timestamptz, updated_at = now() where id = w.id; end if;
    return jsonb_build_object('before', public.professional_before(coalesce(b, public.professional_state(w)), p_contact), 'row', public.agent_professional(p_contact));
  end if;
  if w.id is null then raise exception 'They are not in Professionals'; end if;
  b := public.professional_state(w);
  if coalesce(public.contact_bool(p, 'apart'), false) then
    if cardinality(w.trades) > 0 then raise exception 'A trade isn''t on a register'; end if;
    delete from public.professionals where id = w.id;
    perform public.professional_uncopy(p_contact, w.copied);
  elsif coalesce(public.contact_bool(p, 'off'), false) then
    if cardinality(w.trades) > 0 then delete from public.professionals where id = w.id;
    else update public.professionals set starred_at = null, position = null, why = '', updated_at = now() where id = w.id; end if;
  else perform public.professional_put(p_contact, p); end if;
  return jsonb_build_object('before', public.professional_before(b, p_contact), 'row', public.agent_professional(p_contact));
end $$;
-- his order after a drag: the starred of one kind, every one of them, first to last
create function public.agent_professional_order(p_contacts uuid[]) returns jsonb language plpgsql security definer set search_path = public as $$
declare n integer := coalesce(cardinality(p_contacts), 0);
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if n < 1 or n > 1000 or array_position(p_contacts, null) is not null or n <> (select count(distinct x) from unnest(p_contacts) x) then raise exception 'That isn''t an order'; end if;
  perform public.professional_take(p_contacts);
  update public.professionals w set position = q.o, updated_at = now() from unnest(p_contacts) with ordinality q(id, o)
   where w.contact_id = q.id and w.starred_at is not null and w.position is distinct from q.o;
  return jsonb_build_object('placed', (select count(*) from public.professionals w where w.contact_id = any (p_contacts) and w.starred_at is not null));
end $$;
-- a trade renamed for everyone in it. One of the standard ones is hidden and his own word added; his own is renamed (101's chips, list 'trades')
create function public.agent_trade_rename(p_from text, p_to text) returns jsonb language plpgsql security definer set search_path = public as $$
declare a text := btrim(regexp_replace(coalesce(p_from, ''), '\s+', ' ', 'g')); b text := btrim(regexp_replace(coalesce(p_to, ''), '\s+', ' ', 'g')); ids uuid[]; n integer;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if a = '' or b = '' or length(a) > 80 or length(b) > 80 then raise exception 'Add up to 80 characters'; end if;
  perform pg_advisory_xact_lock(hashtext('public.professionals'));   -- nobody is added under the old word meanwhile
  if public.directory_fold(a) <> public.directory_fold(b) and (exists (select 1 from public.professionals w, unnest(w.trades) t(t) where public.directory_fold(t.t) = public.directory_fold(b))
      or exists (select 1 from public.tap_list_extras t where t.list = 'trades' and public.directory_fold(t.item) = public.directory_fold(b) and t.archived_at is null and not t.hidden)) then
    raise exception 'You already have %. Two trades made one couldn''t be told apart again', b; end if;
  if a <> b then
    if exists (select 1 from public.tap_list_extras t where t.list = 'trades' and lower(btrim(t.item)) = lower(a) and t.archived_at is null and not t.hidden) then
      if lower(a) <> lower(b) and exists (select 1 from public.tap_list_extras t where t.list = 'trades' and lower(btrim(t.item)) = lower(b) and t.hidden) then   -- back to a standard one he had hidden
        perform public.agent_tap_hide('trades', b, false); perform public.agent_tap_extra('trades', a, false);
      else perform public.agent_tap_rename('trades', a, b); end if;
    else
      if lower(a) <> lower(b) then perform public.agent_tap_hide('trades', a, true); end if;
      perform public.agent_tap_extra('trades', b, true);
    end if;
  end if;
  ids := array(select w.contact_id from public.professionals w where exists (select 1 from unnest(w.trades) t where public.directory_fold(t) = public.directory_fold(a)) order by w.contact_id);
  if cardinality(ids) > 0 then perform public.professional_take(ids); end if;
  update public.professionals w set updated_at = now(), trades = public.professional_trades((select jsonb_agg(case when public.directory_fold(t) = public.directory_fold(a) then b else t end order by o) from unnest(w.trades) with ordinality q(t, o)))
   where w.contact_id = any (ids);
  get diagnostics n = row_count;
  return jsonb_build_object('people', n);
end $$;

-- ═══════════════ agents' work details, from their agency's own website ═══════════════
-- { format: 'mre.agents/1', rows: [{ licensee_id, agency_id, phone, email, page, read_on }] }. agency_id: the office they were at when the
-- page was read, so one filed after they moved is still from the old one. Each row is filed or skipped with why; read again, the newer reading stays
create function public.agent_details_file(p_batch jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare e jsonb; i integer := 0; id_ uuid; ag uuid; gone timestamptz; d date; v_ph text; v_em text; pg text; why text; skipped jsonb := '[]'::jsonb; n integer := 0; same integer := 0; got boolean; who text := left(coalesce(auth.jwt()->>'email', 'agent'), 254);
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p_batch) is distinct from 'object' or p_batch->>'format' is distinct from 'mre.agents/1' or jsonb_typeof(p_batch->'rows') is distinct from 'array' then raise exception 'That isn''t a batch of agents'' details (format mre.agents/1)'; end if;
  if jsonb_array_length(p_batch->'rows') not between 1 and 1000 then raise exception 'Between 1 and 1,000 rows in one batch'; end if;
  perform pg_advisory_xact_lock(hashtext('public.directory'));   -- a register refresh finishes first, or waits
  for e in select q.x from jsonb_array_elements(p_batch->'rows') with ordinality q(x, o) order by q.o loop
    i := i + 1; why := null; id_ := null; ag := null; gone := null; d := null;
    if jsonb_typeof(e) <> 'object' then skipped := skipped || jsonb_build_object('n', i, 'why', 'not a row'); continue; end if;
    begin id_ := (e->>'licensee_id')::uuid; exception when others then id_ := null; end;
    begin if coalesce(e->>'read_on', '') ~ '^\d{4}-\d{2}-\d{2}$' then d := (e->>'read_on')::date; end if; exception when others then d := null; end;
    v_ph := btrim(regexp_replace(coalesce(e->>'phone', ''), '\s+', ' ', 'g')); v_em := lower(btrim(coalesce(e->>'email', ''))); pg := btrim(coalesce(e->>'page', ''));
    select p.gone_at into gone from public.licensees p where p.id = id_; got := found;
    begin select g.id into ag from public.agencies g where g.id = (e->>'agency_id')::uuid; exception when others then ag := null; end;
    why := case when not got then 'not an agent in the directory' when gone is not null then 'no longer on the register' when ag is null then 'no office it was read for' when not public.professional_page_ok(pg) then 'not a page these can come from'
      when d is null or d > (now() at time zone 'Pacific/Auckland')::date then 'no day it was read' when v_ph = '' and v_em = '' then 'no phone or email'
      when v_ph <> '' and (length(v_ph) > 60 or v_ph !~ '[0-9]{3}') then 'that isn''t a phone number' when v_em <> '' and (length(v_em) > 254 or not public.directory_email_ok(v_em)) then 'that isn''t an email address'
      when exists (select 1 from public.licensee_details x where x.licensee_id = id_ and x.read_on > d) then 'a newer reading is here already' end;
    if why is not null then skipped := skipped || jsonb_build_object('n', i, 'why', why); continue; end if;
    if exists (select 1 from public.licensee_details x where x.licensee_id = id_ and (x.agency_id, x.phone, x.email, x.page_url, x.read_on) is not distinct from (ag, v_ph, v_em, pg, d)) then same := same + 1; continue; end if;
    insert into public.licensee_details as x (licensee_id, agency_id, phone, email, page_url, read_on, filed_at, filed_by) values (id_, ag, v_ph, v_em, pg, d, now(), who)
      on conflict (licensee_id) do update set agency_id = excluded.agency_id, phone = excluded.phone, email = excluded.email, page_url = excluded.page_url, read_on = excluded.read_on, filed_at = excluded.filed_at, filed_by = excluded.filed_by;
    n := n + 1;
  end loop;
  return jsonb_build_object('filed', n, 'same', same, 'skipped', skipped);
end $$;
-- his own phone or email for an agent: { phone, email }, each words, "" to leave it blank, or null to go back to what their agency's website says
create function public.agent_details_set(p_licensee uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare v_ph text; v_em text; x public.licensee_details; b jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) is distinct from 'object' or not (p ? 'phone' or p ? 'email') then raise exception 'Nothing to save'; end if;
  perform 1 from public.licensees where id = p_licensee for key share; if not found then raise exception 'That agent isn''t in the directory'; end if;
  insert into public.licensee_details (licensee_id) values (p_licensee) on conflict do nothing;
  select * into x from public.licensee_details where licensee_id = p_licensee for update;
  b := jsonb_build_object('phone', x.own_phone, 'email', x.own_email); v_ph := x.own_phone; v_em := x.own_email;
  if p ? 'phone' then v_ph := case when jsonb_typeof(p->'phone') = 'null' then null else public.lead_text(p, 'phone', 60) end; if v_ph <> '' and v_ph !~ '[0-9]{3}' then raise exception 'That doesn''t look like a phone number'; end if; end if;
  if p ? 'email' then v_em := case when jsonb_typeof(p->'email') = 'null' then null else lower(public.lead_text(p, 'email', 254)) end; if v_em <> '' and not public.directory_email_ok(v_em) then raise exception 'That doesn''t look like an email address'; end if; end if;
  update public.licensee_details set own_phone = v_ph, own_email = v_em, own_at = case when v_ph is null and v_em is null then null else now() end, own_by = case when v_ph is null and v_em is null then null else left(coalesce(auth.jwt()->>'email', 'agent'), 254) end where licensee_id = p_licensee;
  return jsonb_build_object('before', b, 'phone', v_ph, 'email', v_em);
end $$;

-- ═══════════════ specialities waiting for his tick ═══════════════
-- { format: 'mre.areas/1', rows: [{ lawyer_id, area, page, read_on }] }
create function public.agent_area_ideas_file(p_batch jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare e jsonb; i integer := 0; id_ uuid; d date; ar text; pg text; why text; skipped jsonb := '[]'::jsonb; n integer := 0; l record; old boolean; there boolean; who text := left(coalesce(auth.jwt()->>'email', 'agent'), 254);
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p_batch) is distinct from 'object' or p_batch->>'format' is distinct from 'mre.areas/1' or jsonb_typeof(p_batch->'rows') is distinct from 'array' then raise exception 'That isn''t a batch of specialities (format mre.areas/1)'; end if;
  if jsonb_array_length(p_batch->'rows') not between 1 and 1000 then raise exception 'Between 1 and 1,000 rows in one batch'; end if;
  perform pg_advisory_xact_lock(hashtext('public.directory'));
  for e in select q.x from jsonb_array_elements(p_batch->'rows') with ordinality q(x, o) order by q.o loop
    i := i + 1; id_ := null; d := null;
    if jsonb_typeof(e) <> 'object' then skipped := skipped || jsonb_build_object('n', i, 'why', 'not a row'); continue; end if;
    begin id_ := (e->>'lawyer_id')::uuid; exception when others then id_ := null; end;
    begin if coalesce(e->>'read_on', '') ~ '^\d{4}-\d{2}-\d{2}$' then d := (e->>'read_on')::date; end if; exception when others then d := null; end;
    ar := btrim(regexp_replace(coalesce(e->>'area', ''), '\s+', ' ', 'g')); pg := btrim(coalesce(e->>'page', ''));
    select x.gone_at, public.directory_shown('lawyer', x.id, public.directory_raw(x))->'v'->'areas' as areas into l from public.lawyers x where x.id = id_;
    if not found then why := 'not a lawyer in the directory'; else
      select x.answer into old from public.lawyer_area_ideas x where x.lawyer_id = id_ and x.area_key = public.directory_fold(ar); there := found;
      why := case when l.gone_at is not null then 'no longer on the register' when ar = '' or length(ar) > 100 then 'no speciality' when not public.professional_page_ok(pg) then 'not a page these can come from'
        when d is null or d > (now() at time zone 'Pacific/Auckland')::date then 'no day it was read' when exists (select 1 from jsonb_array_elements_text(l.areas) z(t) where public.directory_fold(z.t) = public.directory_fold(ar)) then 'they list it already'
        when there and old is false then 'turned down before' when there then 'here already' end;
    end if;
    if why is not null then skipped := skipped || jsonb_build_object('n', i, 'why', why); continue; end if;
    insert into public.lawyer_area_ideas (lawyer_id, area, page_url, read_on, filed_by) values (id_, ar, pg, d, who); n := n + 1;
  end loop;
  return jsonb_build_object('filed', n, 'skipped', skipped);
end $$;
-- p_yes: true, tick it (saved as his own correction of the lawyer's areas); false, turn it down; null, undo either
create function public.agent_area_idea(p_id uuid, p_yes boolean) returns jsonb language plpgsql security definer set search_path = public as $$
declare x public.lawyer_area_ideas; cur jsonb; has boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('public.directory'));   -- agent_directory_correct's own, before the areas are read
  select * into x from public.lawyer_area_ideas where id = p_id for update;
  if x.id is null then raise exception 'Not found'; end if;
  if x.answer is not distinct from p_yes then return public.directory_shown('lawyer', x.lawyer_id, public.directory_record('lawyer', x.lawyer_id)->'raw'); end if;
  cur := public.directory_shown('lawyer', x.lawyer_id, public.directory_record('lawyer', x.lawyer_id)->'raw')->'v'->'areas';
  has := exists (select 1 from jsonb_array_elements_text(cur) z(t) where public.directory_fold(z.t) = x.area_key);
  if p_yes and not has then perform public.agent_directory_correct('lawyer', x.lawyer_id, 'areas', cur || to_jsonb(x.area));
  elsif x.added and p_yes is distinct from true and has then   -- never one that was on their list before the tick
    perform public.agent_directory_correct('lawyer', x.lawyer_id, 'areas', (select coalesce(jsonb_agg(z.t), '[]'::jsonb) from jsonb_array_elements_text(cur) z(t) where public.directory_fold(z.t) <> x.area_key));
  end if;
  update public.lawyer_area_ideas set answer = p_yes, added = coalesce(p_yes, false) and not has, answered_at = case when p_yes is not null then now() end, answered_by = case when p_yes is not null then left(coalesce(auth.jwt()->>'email', 'agent'), 254) end where id = x.id;
  return public.directory_shown('lawyer', x.lawyer_id, public.directory_record('lawyer', x.lawyer_id)->'raw');
end $$;

-- ═══════════════ joining two people ═══════════════
-- why these two can't be one: '' when they can. Two different people on the registers now, or a register's person and a trade
create function public.professional_join_no(p_dup uuid, p_target uuid) returns text language plpgsql stable security definer set search_path = public as $$
declare a public.professionals; b public.professionals; af boolean; bf boolean;
begin
  select * into a from public.professionals where contact_id = p_dup; select * into b from public.professionals where contact_id = p_target;
  if a.id is null or b.id is null or (cardinality(a.trades) > 0 and cardinality(b.trades) > 0) then return ''; end if;
  -- one whose register entry has gone gives way
  af := public.professional_left(a);
  bf := public.professional_left(b);
  if af or bf then return ''; end if;
  if cardinality(a.trades) > 0 or cardinality(b.trades) > 0 then return 'One is on a register and the other is a recommended trade. Take that one off Trades first'; end if;
  return 'They are two different people on the registers of lawyers and agents';
end $$;
-- has the register entry of this professional gone
create function public.professional_left(w public.professionals) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.lawyers x where x.id = w.lawyer_id and x.gone_at is not null) or exists (select 1 from public.licensees x where x.id = w.licensee_id and x.gone_at is not null)
$$;
-- what he is told before a join, when a star won't come through it: an agent is never starred. As professional_join decides it: the kept one's entry,
-- unless that has gone and the other's hasn't
create function public.professional_join_says(p_dup uuid, p_target uuid) returns text language sql stable security definer set search_path = public as $$
  select coalesce((select 'They will be on your list as an agent, so the star goes.' from public.professionals a join public.professionals b on b.contact_id = p_target where a.contact_id = p_dup
    and (a.starred_at is not null or b.starred_at is not null) and case when public.professional_left(b) and not public.professional_left(a) then a.licensee_id else b.licensee_id end is not null), '')
$$;
-- the professional's side of the one that goes, onto the one kept. Both people are held FOR UPDATE by the join. The row that goes is kept whole on the
-- archived record (custom.professional), so it can be put back by hand
create function public.professional_join(p_dup uuid, p_target uuid) returns void language plpgsql security definer set search_path = public as $$
declare a public.professionals; b public.professionals; no text; k public.professionals; af boolean; bf boolean;
begin
  select * into a from public.professionals where contact_id = p_dup for update nowait;
  if a.id is null then return; end if;
  update public.crm_contacts set custom = coalesce(custom, '{}'::jsonb) || jsonb_build_object('professional', to_jsonb(a)) where id = p_dup;
  select * into b from public.professionals where contact_id = p_target for update nowait;
  -- one the kept person had from somewhere else isn't a copy of ours
  a.copied := array(select x from unnest(a.copied) x where not exists (select 1 from public.crm_contact_methods m join public.crm_contact_methods o on o.contact_id = p_dup and o.kind = m.kind and o.value_norm = m.value_norm
    where m.contact_id = p_target and m.kind || ':' || m.value_norm = x and m.found_where is distinct from o.found_where));
  if b.id is null then update public.professionals set contact_id = p_target, copied = a.copied, updated_at = now() where id = a.id; return; end if;
  perform pg_advisory_xact_lock(hashtext('public.directory'));   -- a refresh can't bring an entry back, or take one off, between here and the end
  no := public.professional_join_no(p_dup, p_target); if no <> '' then raise exception 'These two can''t be joined. %. Nothing has changed', no; end if;
  af := public.professional_left(a);
  bf := public.professional_left(b);
  delete from public.professionals where id = a.id;
  k := b;
  k.copied := b.copied || a.copied;
  if af and not bf then perform public.professional_regrow(case when a.lawyer_id is not null then 'lawyer' else 'agent' end, coalesce(a.lawyer_id, a.licensee_id), case when a.lawyer_id is not null then b.lawyer_id else b.licensee_id end);
  elsif bf and not af then perform public.professional_regrow(case when b.lawyer_id is not null then 'lawyer' else 'agent' end, coalesce(b.lawyer_id, b.licensee_id), case when b.lawyer_id is not null then a.lawyer_id else a.licensee_id end); end if;
  if bf and not af then k.lawyer_id := a.lawyer_id; k.licensee_id := a.licensee_id; k.trades := a.trades; k.firm_seen := a.firm_seen; k.gone_seen := a.gone_seen;
  elsif cardinality(a.trades) > 0 and cardinality(b.trades) > 0 then k.trades := (public.directory_areas(to_jsonb(b.trades || a.trades)))[1:30]; end if;
  -- a star on either stays, unless they are an agent now
  if k.licensee_id is not null then k.starred_at := null; k.position := null;
  else k.starred_at := least(b.starred_at, a.starred_at); k.position := case when b.starred_at is not null then b.position else a.position end;
    if k.lawyer_id is not null and k.starred_at is not null and b.starred_at is null and k.lawyer_id = b.lawyer_id then select x.firm_id, x.gone_at into k.firm_seen, k.gone_seen from public.lawyers x where x.id = k.lawyer_id; end if; end if;
  k.why := coalesce(nullif(b.why, ''), a.why);
  update public.professionals x set lawyer_id = k.lawyer_id, licensee_id = k.licensee_id, trades = k.trades, starred_at = k.starred_at, position = k.position, firm_seen = k.firm_seen, gone_seen = k.gone_seen, why = k.why, copied = k.copied, updated_at = now() where x.id = b.id;
  if a.why <> '' and b.why <> '' and a.why <> b.why then
    update public.crm_contacts set notes = concat_ws(E'\n', nullif(notes, ''), 'From the record joined on ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY') || ', what you said of their work: ' || rtrim(a.why, '. ') || '.') where id = p_target; end if;
end $$;

create or replace function public.person_join_carry(p_dup uuid, p_target uuid) returns void language plpgsql set search_path = public as $$
begin
  if p_dup is null or p_target is null or p_dup = p_target then return; end if;
  insert into public.crm_contact_tags (contact_id, tag_id) select p_target, x.tag_id from public.crm_contact_tags x where x.contact_id = p_dup on conflict do nothing;
  insert into public.crm_property_links as y (contact_id, property_id, role, is_current, started_on, notes, source)
  select p_target, x.property_id, x.role, true, x.started_on, x.notes, x.source from public.crm_property_links x where x.contact_id = p_dup and x.role in ('enquirer', 'open_home_attendee', 'viewing') and x.is_current
  on conflict (contact_id, property_id, role) do update set started_on = case when y.is_current then greatest(y.started_on, excluded.started_on) else excluded.started_on end, is_current = true, ended_on = null;
  update public.crm_contacts t set card_doc_id = d.card_doc_id from public.crm_contacts d where t.id = p_target and d.id = p_dup and t.card_doc_id is null and public.person_card_fits(p_target, d.card_doc_id);
  perform public.lockedon_join(p_dup, p_target);   -- 107: and what LockedOn has said of them
  perform public.professional_join(p_dup, p_target);   -- 115: and their place in Professionals
end $$;

-- a line each in the list of what a join does, and in what he is shown before it. Put into the text that is there now, so a job between this one's writing and
-- its going live (112 changes double_plan) keeps its own lines; it stops if the place isn't there once
do $x$ declare r record; f text; begin
  for r in select * from (values
      ('public.double_known(text)', E'    -- homes: every foreign key to properties\n', E'    (\'person\', \'professionals.contact_id\', \'moves\', \'their place in Professionals: the star, the trades and what was said of their work\'),   -- 115\n', false),
      ('public.double_plan(text,uuid,uuid)', E'    if exists (select 1 from public.report_signups y where y.contact_id = p_go) then m := m || \'the sales report sign-up\'::text; end if;\n',
        E'    if exists (select 1 from public.professionals y where y.contact_id = p_go) then m := m || \'their place in Professionals\'::text; end if;   -- 115\n    if no = \'\' then no := public.professional_join_no(p_go, p_keep); end if;   -- 115\n    if public.professional_join_says(p_go, p_keep) <> \'\' then s := s || public.professional_join_says(p_go, p_keep); end if;   -- 115\n', true)) v(fn, place, line, after_) loop
    f := pg_get_functiondef(r.fn::regprocedure);
    if (length(f) - length(replace(f, r.place, ''))) <> length(r.place) then raise exception 'STOPPED: 115 can''t find its place in %', r.fn; end if;
    execute replace(f, r.place, case when r.after_ then r.place || r.line else r.line || r.place end);
  end loop;
end $x$;

-- ═══════════════ one search bar (114) ═══════════════
-- what somebody in Professionals is, in a line under their name: "Lawyer, their firm", "Agent, their agency", "Builders, Painters". Null for anyone else
create function public.professional_brief(p_contact uuid) returns text language sql stable security definer set search_path = public as $$
  select case when w.lawyer_id is not null then concat_ws(', ', 'Lawyer', (select nullif(public.directory_shown('firm', f.id, public.directory_raw(f))->'v'->>'name', '') from public.lawyers l join public.law_firms f on f.id = l.firm_id where l.id = w.lawyer_id))
      when w.licensee_id is not null then concat_ws(', ', 'Agent', (select nullif(public.directory_shown('agency', g.id, public.directory_raw(g))->'v'->>'agency', '') from public.licensees a join public.agencies g on g.id = a.agency_id where a.id = w.licensee_id))
      else array_to_string(w.trades, ', ') end
    from public.professionals w where w.contact_id = p_contact
$$;
-- the lines they are found by: the name the register has, when it isn't the one on their profile, an agent's office, a lawyer's specialities, his line on
-- them, and the phone or email that isn't on their profile already (never a closed one, nor one of somebody not to be contacted: as professional_rows)
create function public.professional_lines() returns table (cid uuid, a text, t text) language sql stable security definer set search_path = public as $$
  with sh as materialized (select public.professional_shut() v),
  w as (select x.contact_id, x.why, x.dnc, x.nm, coalesce(l.v->>'name', public.directory_shown('licensee', a.id, public.directory_raw(a))->'v'->>'name') reg, public.directory_shown('agency', g.id, public.directory_raw(g))->'v'->>'office' office, l.v lv, d.own_phone, d.own_email, case when d.agency_id is not distinct from a.agency_id then d.phone end phone, case when d.agency_id is not distinct from a.agency_id then d.email end email
      from (select z.*, public.contact_who(c) nm, public.professional_no(c.id, c.status) dnc from public.professionals z join public.crm_contacts c on c.id = z.contact_id) x left join lateral (select public.directory_shown('lawyer', y.id, public.directory_raw(y))->'v' v from public.lawyers y where y.id = x.lawyer_id) l on true
      left join public.licensees a on a.id = x.licensee_id left join public.agencies g on g.id = a.agency_id left join public.licensee_details d on d.licensee_id = x.licensee_id)
  select w.contact_id, 'why', w.why from w where w.why <> ''
  union all select w.contact_id, 'name', w.reg from w where coalesce(w.reg, '') <> '' and public.directory_fold(w.reg) <> public.directory_fold(w.nm)
  union all select w.contact_id, 'office', w.office from w where coalesce(w.office, '') <> ''
  union all select w.contact_id, 'lawyer', string_agg(e.v, ', ' order by e.n) from w cross join lateral jsonb_array_elements_text(case when jsonb_typeof(w.lv->'areas') = 'array' then w.lv->'areas' else '[]'::jsonb end) with ordinality e(v, n) group by w.contact_id
  union all select r.contact_id, r.a, r.t from (select w.contact_id, w.dnc, 'phone' a, coalesce(w.lv->>'phone', w.own_phone, w.phone) t from w union all select w.contact_id, w.dnc, 'email', coalesce(w.lv->>'email', w.own_email, w.email) from w) r
   where not r.dnc and public.professional_open(r.t, (select sh.v from sh)) <> '' and not exists (select 1 from public.crm_contact_methods m where m.contact_id = r.contact_id and m.value_norm = public.crm_norm_value(r.a, r.t))
$$;
-- 114's own two functions, each piece put where it stands once in the text that is there now; it stops if it can't find a place. tests/professionals-undo.sql
-- puts the same pieces back. offset 0: the closed numbers are worked out once for a search, not once for every agent
create function public.professional_search_text(p_fn text, p_on boolean) returns text language plpgsql stable set search_path = public as $$
declare f text := pg_get_functiondef(p_fn::regprocedure); r record; a text; b text; begin
  for r in select * from (values
      ('public.search_rows()', $a$  -- homes (an owner's name is on the home's own name line, so here it is only what that doesn't say)
$a$, $b$  -- somebody in Professionals (115)
  return query select null::uuid, y.cid, null::uuid, 'pro'::text, y.a, null::jsonb, null::timestamptz, null::text, false, array[y.t], null::uuid, null::timestamptz from public.professional_lines() y;
  -- homes (an owner's name is on the home's own name line, so here it is only what that doesn't say)
$b$),
      ('public.agent_search(text,jsonb)', $a$      or (not exists (select 1 from public.crm_communication_links z join$a$, $b$      or (not exists (select 1 from public.professionals z where z.contact_id = y.id) and not exists (select 1 from public.crm_communication_links z join$b$),
      ('public.agent_search(text,jsonb)', $a$select concat_ws(' · ', nullif(btrim(c.organisation_name), ''), coalesce($a$, $b$select concat_ws(' · ', nullif(btrim(c.organisation_name), ''), public.professional_brief(c.id), coalesce($b$),
      ('public.agent_search(text,jsonb)', $a$x.phone from public.directory_lawyers_read(false) x union all$a$, $b$x.phone from public.directory_lawyers_read(false) x where not exists (select 1 from public.professionals w join public.crm_contacts c on c.id = w.contact_id where w.lawyer_id = x.id and c.archived_at is null) union all$b$),
      ('public.agent_search(text,jsonb)', $a$, '' from public.directory_licensees_read(false) x),$a$, $b$, public.professional_open(coalesce(k.own_phone, case when k.agency_id is not distinct from x.agency_id then k.phone end, ''), sh.v) from public.directory_licensees_read(false) x cross join (select public.professional_shut() v offset 0) sh left join public.licensee_details k on k.licensee_id = x.id where not exists (select 1 from public.professionals w join public.crm_contacts c on c.id = w.contact_id where w.licensee_id = x.id and c.archived_at is null)),$b$)) v(fn, was, now_) where fn = p_fn loop
    a := case when p_on then r.was else r.now_ end; b := case when p_on then r.now_ else r.was end;
    if (length(f) - length(replace(f, a, ''))) <> length(a) then raise exception 'STOPPED: 115 can''t find its place in %', p_fn; end if;
    f := replace(f, a, b);
  end loop;
  return f;
end $$;
do $x$ begin execute public.professional_search_text('public.search_rows()', true); execute public.professional_search_text('public.agent_search(text,jsonb)', true); end $x$;

-- ═══════════════ privileges ═══════════════
revoke all on function public.professional_kind(public.professionals), public.professional_trades(jsonb), public.professional_page_ok(text), public.professional_state(public.professionals), public.professional_take(uuid[]),
  public.professional_rows(uuid), public.professional_maybe(text, text, text, text, text), public.professional_put(uuid, jsonb), public.professional_join(uuid, uuid),
  public.professional_join_no(uuid, uuid), public.professional_join_says(uuid, uuid), public.professional_regrow(text, uuid, uuid), public.professional_open(text, text[]), public.professional_shut(),
  public.professional_no(uuid, text), public.professional_lists(jsonb, text), public.professional_before(jsonb, uuid), public.professional_said(jsonb), public.professional_ungrow(text, uuid, uuid, jsonb), public.professional_uncopy(uuid, text[]), public.professional_left(public.professionals),
  public.professional_no_text(text), public.professional_brief(uuid), public.professional_lines(), public.professional_search_text(text, boolean) from public, anon, authenticated, service_role;
revoke all on function public.agent_professionals(), public.agent_professional(uuid), public.agent_professional_make(text, uuid, jsonb), public.agent_professional_save(uuid, jsonb), public.agent_professional_order(uuid[]), public.agent_trade_rename(text, text),
  public.agent_details_file(jsonb), public.agent_details_set(uuid, jsonb), public.agent_area_ideas_file(jsonb), public.agent_area_idea(uuid, boolean), public.agent_professional_site(text, boolean, date, text) from public, anon;
grant execute on function public.agent_professionals(), public.agent_professional(uuid), public.agent_professional_make(text, uuid, jsonb), public.agent_professional_save(uuid, jsonb), public.agent_professional_order(uuid[]), public.agent_trade_rename(text, text),
  public.agent_details_file(jsonb), public.agent_details_set(uuid, jsonb), public.agent_area_ideas_file(jsonb), public.agent_area_idea(uuid, boolean), public.agent_professional_site(text, boolean, date, text) to authenticated;
