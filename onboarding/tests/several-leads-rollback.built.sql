-- Rollback test for migration 061 (Several leads, one contact). Run with onboarding/tests/several-leads-rollback.js, which puts the whole
-- migration inside the block, runs the checks and then raises, which undoes it all. Nothing is kept. Needs 059 and 060 applied first (on
-- live they are; on the local stand-in chain: tests/leads-standin.sql, then 058, 059, 060 and tests/several-leads-standin.sql). The output
-- is the exception message: values in lower case; a line in CAPITALS means a value was wrong or something that should have been refused
-- was allowed. The agent is simulated with request.jwt.claims. Made-up names and addresses only ("Mary Sample", "12 Goal Road"); nothing
-- sends email.
do $t$
declare out text := ''; r jsonb; r2 jsonb; n int; f record; bad text := ''; chg text := '';
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  sig0 bigint; sigsha text; sig1 bigint; sigsha1 text; g0 text; g1 text; with0 int; b0 jsonb; b1 jsonb; dbt0 text; lc0 int; pc0 int; cc0 int;
  mary uuid; ned uuid; dev uuid; dup uuid; old uuid; l1 uuid; l2 uuid; l3 uuid; l4 uuid; pid uuid; v uuid; lk uuid; tg uuid; otto uuid;
begin
  select count(*), md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig0, sigsha from public.signatures;
  select md5(pg_get_functiondef('public.guard_signed_agreement()'::regprocedure)) into g0;
  select jsonb_object_agg(p.proname, md5(p.prosrc)) into b0 from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname like any (array['agent_lead%', 'agent_person%', 'agent_people%', 'agent_contact_save', 'person_find', 'person_link']);
  -- the doubts that are not on leads, and the counts, before anything
  select md5(coalesce(string_agg(id::text || coalesce(doubt, '') || coalesce(doubt_contact_id::text, ''), ',' order by id), '')), count(*) into dbt0, n from public.person_links where doubt is not null and source <> 'lead';
  out := out || 'before: leads ' || (select count(*) from public.leads) || ', with a person ' || (select count(*) from public.leads where contact_id is not null) || ', people ' || (select count(*) from public.crm_contacts) || ', doubts not on leads ' || n || '; ';
  -- a lead made before 061 (so the backfill is exercised even where there are none yet); the expected figure is read from the data
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_lead_create('{"kind":"seller","address":"1 Before Street, Kenmure, Dunedin","name":"Bea Before"}');
  select count(*) into with0 from public.leads where contact_id is not null;
  select count(*) into lc0 from public.leads; select count(*) into pc0 from public.person_links; select count(*) into cc0 from public.crm_contacts;

  execute $mig$-- 061: Several leads, one contact (Tim, 8 December 2026; brief "Several leads, one contact", Leads pass 1 follow-on). NOT applied.
--
-- Tim's decisions (8 December 2026, his own answers):
--   1. One person can carry several goals. Each goal is its own lead, with its own place, notes, one next step and its own ending.
--      Closing or filing one never touches the others ("Never assume. People are fickle").
--   2. A call or visit is logged once on the person and shows on all their goals.
--   3. "I've connected" is about the person: one tap covers every goal of theirs.
--   5. People working together on one goal: one lead holding each person with their part, one marked to connect with first.
--      Connecting with one person does not connect the others.
--   6. The person is never typed twice. A possible match with someone already on record always waits for his tap.
--
-- What changes:
--   * lead_people: the people on a lead, each with their part (owner, owner selling together, buyer, buying together, developer,
--     neighbour, family, adviser, other) and one marked connect_first. It holds no contact details (those stay on the person record).
--     Tim reads it; only the agent_lead_* functions write it. leads.contact_id stays, and is always the connect_first person, so
--     everything live that reads leads.contact_id keeps working. Backfilled with one row per lead that has a person.
--   * Each person on a lead gets a person_links row with the new source 'lead_person' (source_id = their lead_people row). That is how
--     the First visit's "From your lead" files every person on the lead by their existing record: the First visit's own matching
--     (person_find, unchanged) finds a person by name among the person_links rows of the property. person_links' source check gains
--     'lead_person'; its unique rule (source, source_id) is unchanged.
--   * agent_lead_create (from its live 060 body, lines added marked 061): a goal for a person already on record (p.contact_id, no
--     retyping, no person_find); a seller goal with no address for such a person; and when a new person is made from a name, a
--     possible match (same name and a shared phone or message handle, or the same name with no contact details on either side) is
--     recorded as a doubt on that lead's person_links row. Nothing is joined by itself, and a capture is never refused for it.
--   * agent_person_link_resolve (from its live 059 body, one branch added, marked 061): "Same person" on a lead's doubt moves the lead,
--     its person on the lead, its steps and its touches to the existing person; the existing rule decides whether the duplicate is
--     archived. "Someone else" clears the doubt as before.
--   * agent_person_connect: one person goes lead to contact and every open goal of theirs is marked connected. agent_lead_connect
--     stays for the live page but now connects only the person to connect with first (it no longer makes the lead's other owners
--     contacts).
--   * agent_lead_people_add and agent_lead_people_set: put a person on a goal with their part, change a part, mark who to connect with
--     first, take a person off a goal (never the last one, never the one to connect with first, never deleting a person).
--     agent_lead_person keeps every existing role; "main" and "owner" now also keep lead_people in step.
--   * agent_lead_touch: an optional contact_id (one of the goal's people; default the person to connect with first).
--   * agent_lead_save: an address already held by another place that is NOT a property file says so in its own words, and
--     agent_lead_use_record points the lead at that record on Tim's tap. Never onto a property file by this route.
--   * agent_person_archive and agent_person_restore: a person on no property file, agreement, offer, Questions before we meet, AML file
--     or open goal is archived (crm_contacts.archived_at, with the new archived_by), and brought back. Nothing is deleted.
--     agent_people_archived lists them for People's "Archived" fold.
--   * Reading: agent_leads, agent_lead_get, agent_person_get and agent_lead_people_for gain fields; none is removed or renamed.
--
-- Additive otherwise: one table, one column, one widened check. Signed records, signatures, fingerprints and their triggers are not
-- touched; person_find, person_link and the First visit's functions are not changed.

-- ───── the people on a lead ─────
create table public.lead_people (
  id uuid primary key default gen_random_uuid(),
  lead_id uuid not null references public.leads(id) on delete cascade,
  contact_id uuid not null references public.crm_contacts(id) on delete cascade,
  part text not null check (part in ('owner', 'co_owner', 'buyer', 'co_buyer', 'developer', 'neighbour', 'family', 'adviser', 'other')),
  connect_first boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (lead_id, contact_id)
);
comment on table public.lead_people is 'The people on a lead (061), each with their part; one is connect_first and is always leads.contact_id. No contact details here.';
create unique index lead_people_one_first on public.lead_people (lead_id) where connect_first;
create index lead_people_contact on public.lead_people (contact_id);
create trigger touch_lead_people before update on public.lead_people for each row execute function public.touch_updated();
alter table public.lead_people enable row level security;
create policy lead_people_agent_read on public.lead_people for select to authenticated using (public.is_agent());
revoke all on public.lead_people from anon;
revoke insert, update, delete, truncate, trigger, references on public.lead_people from authenticated;

alter table public.person_links drop constraint person_links_source_check;
alter table public.person_links add constraint person_links_source_check check (source in ('property_people', 'agreement_people', 'prelisting', 'offer_signer',
  'lawyer_link', 'ql_listing', 'ql_seller_lead', 'lead', 'lead_person'));

-- who archived a person by hand (agent_person_archive); a person joined to another record keeps this empty, so only Tim's own
-- archiving can be brought back from People
alter table public.crm_contacts add column archived_by text check (archived_by is null or length(archived_by) <= 254);

-- (review F4) each goal keeps its own "what they want": a want saved for a goal carries its lead; one per goal. lead_id null is the
-- person-level want that exists today (agent_contact_save, unchanged for the live page). Every want stays saved with no property, so a
-- lead's second-hand notes never become a property's answers through qa_from_profile.
alter table public.crm_profiles add column lead_id uuid references public.leads(id) on delete cascade;
create unique index crm_profiles_one_per_lead on public.crm_profiles (lead_id) where lead_id is not null;

-- (re-review R4) when a person became a contact through the portal, so a goal keeps that date when connect first moves away and back.
-- Backfilled from the earliest goal they connected on.
alter table public.crm_contacts add column contact_since timestamptz;
update public.crm_contacts c set contact_since = x.at from (select contact_id, min(connected_at) at from public.leads where contact_id is not null and connected_at is not null group by contact_id) x
 where x.contact_id = c.id and c.relationship <> 'lead';

-- the existing leads: the person to connect with is on the lead, connect first (an owner on a seller lead, a buyer on a buyer lead)
insert into public.lead_people (lead_id, contact_id, part, connect_first)
select l.id, l.contact_id, case when l.kind = 'seller' then 'owner' else 'buyer' end, true from public.leads l where l.contact_id is not null;
insert into public.person_links (contact_id, source, source_id, property_id, role, matched_by)
select lp.contact_id, 'lead_person', lp.id, l.property_id, null, 'record' from public.lead_people lp join public.leads l on l.id = lp.lead_id;

-- ───── helpers (internal) ─────
-- a person on a lead with a part (null keeps their part, or the kind's own for someone new), and their own person_links row; marking
-- one connect_first unmarks the one before (the caller keeps leads.contact_id in step)
create or replace function public.lead_people_put(p_lead uuid, p_contact uuid, p_part text, p_first boolean) returns uuid
language plpgsql security definer set search_path = public as $$
declare l public.leads; rid uuid;
begin
  select * into l from public.leads where id = p_lead;
  if l.id is null then raise exception 'Lead not found'; end if;
  if p_part is not null and p_part not in ('owner', 'co_owner', 'buyer', 'co_buyer', 'developer', 'neighbour', 'family', 'adviser', 'other') then raise exception 'Choose their part'; end if;
  if p_first then update public.lead_people set connect_first = false where lead_id = p_lead and connect_first and contact_id <> p_contact; end if;
  insert into public.lead_people as x (lead_id, contact_id, part, connect_first)
  values (p_lead, p_contact, coalesce(p_part, case when l.kind = 'seller' then 'owner' else 'buyer' end), coalesce(p_first, false))
  on conflict (lead_id, contact_id) do update set part = coalesce(p_part, x.part), connect_first = x.connect_first or excluded.connect_first
  returning id into rid;
  insert into public.person_links as y (contact_id, source, source_id, property_id, role, matched_by)
  values (p_contact, 'lead_person', rid, l.property_id, null, 'record')
  on conflict (source, source_id) do update set contact_id = excluded.contact_id, property_id = excluded.property_id, updated_at = now()
   where y.contact_id is distinct from excluded.contact_id or y.property_id is distinct from excluded.property_id;
  return rid;
end $$;

-- (review F2) a possible match for a person just made from a name or details: someone else on record (not archived) with the same
-- normalised name, whatever contact details either side holds; or a phone, mobile, email or message handle shared with someone of a
-- different name. The words say which. Only ever offered to Tim; never joined, and a capture is never refused for it.
create or replace function public.lead_possible_same(p_contact uuid, out contact_id uuid, out words text) language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare nm text; o record; k text;
begin
  select public.norm_name(coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, '')) into nm from public.crm_contacts c where c.id = p_contact;
  -- a shared way to reach them, with the kind that is shared (mobile and phone count as one)
  for o in select x.id, coalesce(nullif(x.display_name, ''), x.legal_name, x.preferred_name, '') nm2,
        coalesce(nm, '') <> '' and nm in (public.norm_name(x.display_name), public.norm_name(x.legal_name), public.norm_name(x.preferred_name)) same_name,
        (select case when b.kind in ('mobile', 'phone') then 'number' when b.kind = 'email' then 'email' else 'message handle' end
           from public.crm_contact_methods a join public.crm_contact_methods b on b.contact_id = x.id and b.value_norm = a.value_norm and coalesce(a.value_norm, '') <> ''
            and (b.kind = a.kind or (a.kind in ('mobile', 'phone') and b.kind in ('mobile', 'phone')))
          where a.contact_id = p_contact and a.kind in ('mobile', 'phone', 'email', 'social') limit 1) shared
      from public.crm_contacts x where x.id <> p_contact and x.archived_at is null
     order by x.created_at, x.id loop
    if o.same_name and o.shared is not null then contact_id := o.id; words := 'Same name and the same ' || o.shared || ' as ' || o.nm2 || ', already on record. Check whether they are the same person.'; return; end if;
    if contact_id is null and o.same_name then contact_id := o.id; k := 'name'; words := 'Same name as ' || o.nm2 || ', already on record. Check whether they are the same person.'; end if;
    if contact_id is null and o.shared is not null then contact_id := o.id; k := 'value'; words := 'Same ' || o.shared || ' as ' || o.nm2 || ', already on record with a different name. Check whether they are the same person.'; end if;
  end loop;
end $$;

-- (review F5, re-review R2 and R4) a goal counts as connected exactly when its person to connect with first is a contact, and then its
-- date is the day that person became a contact: crm_contacts.contact_since, else the earliest goal they connected on, else now (which is
-- then kept as contact_since). Called wherever a goal's person to connect with first is set or changes, and when someone connects.
-- To count anyone on a shared goal instead (Tim is being asked), this is the one rule to change.
create or replace function public.lead_stamp_connected(p_lead uuid) returns void language plpgsql security definer set search_path = public as $$
declare cid uuid; rel text;
begin
  select l.contact_id, c.relationship into cid, rel from public.leads l left join public.crm_contacts c on c.id = l.contact_id where l.id = p_lead;
  if cid is null or rel is null or rel = 'lead' then update public.leads set connected_at = null where id = p_lead and connected_at is not null; return; end if;
  update public.crm_contacts set contact_since = coalesce((select min(x.connected_at) from public.leads x where x.contact_id = cid and x.connected_at is not null), now()) where id = cid and contact_since is null;
  update public.leads set connected_at = (select contact_since from public.crm_contacts where id = cid) where id = p_lead and connected_at is distinct from (select contact_since from public.crm_contacts where id = cid);
end $$;
-- one person goes lead to contact (dormant), and the goals where they are the one to connect with first count as connected. Nobody else changes.
create or replace function public.lead_connect_person(p_contact uuid) returns int language plpgsql security definer set search_path = public as $$
declare n int := 0; lid uuid;
begin
  update public.crm_contacts set relationship = 'contact', temperature = 'dormant', contact_since = coalesce(contact_since, now()) where id = p_contact and relationship = 'lead';
  for lid in select id from public.leads where status = 'open' and contact_id = p_contact loop perform public.lead_stamp_connected(lid); n := n + 1; end loop;
  return n;
end $$;

-- "Same person" on a lead's doubt: the lead, its person on the lead (their part kept; connect first kept by whichever had it), its steps,
-- its touches and its own "what they want" move from the duplicate to the person already on record. (review F3) The duplicate's owner
-- link from that place ends unless another goal of theirs is at the same place, so the lead and the First visit list each person once.
-- (review F1) When the duplicate is left with nothing else (the resolve then archives it), everything Tim typed on it comes across: the
-- people around them (both ways), "what they want", the notes (appended under a dated line), the tags, the places they own, the touches,
-- steps and "told you about it" elsewhere; and the archived record says who it was joined to. (re-review R1) Never refused: a want that
-- has no free place is written out in plain words into the kept person's notes. Called only by agent_person_link_resolve.
create or replace function public.lead_person_join(p_lead uuid, p_dup uuid, p_target uuid) returns void language plpgsql security definer set search_path = public as $$
declare d public.lead_people; t public.lead_people; l public.leads; w public.crm_profiles; gone boolean; said text; dt text := to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY');
begin
  if p_lead is null or p_dup is null or p_target is null or p_dup = p_target then return; end if;
  select * into l from public.leads where id = p_lead;
  select * into d from public.lead_people where lead_id = p_lead and contact_id = p_dup for update;
  select * into t from public.lead_people where lead_id = p_lead and contact_id = p_target for update;
  if d.id is not null and t.id is not null then
    -- both are on this lead: the duplicate's row (and its person_links row, which may be the doubt being resolved) becomes the
    -- target's; the target's own second row goes
    delete from public.person_links where source = 'lead_person' and source_id = t.id;
    delete from public.lead_people where id = t.id;
    update public.lead_people set contact_id = p_target, part = t.part, connect_first = d.connect_first or t.connect_first where id = d.id;
  elsif d.id is not null then
    update public.lead_people set contact_id = p_target where id = d.id;
  end if;
  update public.person_links set contact_id = p_target, updated_at = now() where source = 'lead_person' and source_id = d.id and contact_id = p_dup;
  update public.person_links set contact_id = p_target, updated_at = now() where source = 'lead' and source_id = p_lead and contact_id = p_dup;
  update public.leads set contact_id = p_target where id = p_lead and contact_id = p_dup;
  perform public.lead_stamp_connected(p_lead);   -- (R2) joined onto a contact: the goal is connected
  update public.leads set told_by_contact_id = p_target where id = p_lead and told_by_contact_id = p_dup;
  update public.crm_tasks set contact_id = p_target where lead_id = p_lead and contact_id = p_dup;
  update public.crm_communication_links x set contact_id = p_target where x.lead_id = p_lead and x.contact_id = p_dup
     and not exists (select 1 from public.crm_communication_links y where y.communication_id = x.communication_id and y.contact_id = p_target
                      and coalesce(y.property_id, '00000000-0000-0000-0000-000000000000') = coalesce(x.property_id, '00000000-0000-0000-0000-000000000000') and y.role = x.role);
  -- this goal's own "what they want" belongs to the goal
  update public.crm_profiles set contact_id = p_target where lead_id = p_lead and contact_id = p_dup;
  -- an owner link the duplicate had from this lead's place goes to the target (never reviving a link a file ended)
  if l.property_id is not null and exists (select 1 from public.crm_property_links o where o.contact_id = p_dup and o.property_id = l.property_id and o.role = 'owner' and o.is_current and o.source = 'lead') then
    insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source) values (p_target, l.property_id, 'owner', true, current_date, 'lead')
    on conflict (contact_id, property_id, role) do update set
      is_current = case when x.source = 'lead' then true else x.is_current end,
      ended_on = case when x.source = 'lead' then null else x.ended_on end;
    -- (F3) and the duplicate's own ends, unless another goal of theirs is at the same place
    if not exists (select 1 from public.lead_people x join public.leads o on o.id = x.lead_id where x.contact_id = p_dup and o.property_id = l.property_id) then
      update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = p_dup and property_id = l.property_id and role = 'owner' and source = 'lead';
    end if;
  end if;
  -- (F1) the same test the resolve uses to archive the duplicate: nothing left that names them
  gone := not exists (select 1 from public.person_links x where x.contact_id = p_dup) and not exists (select 1 from public.aml_files x where x.contact_id = p_dup);
  if not gone then return; end if;
  -- what they want: a person-level want moves to the target when the target has none of that kind; otherwise it goes onto this goal if
  -- the goal has none; otherwise every filled field is written into the kept person's notes under a dated line, and the row stays on the
  -- archived record (two records can share a name, so the words never name them: "the record joined on <date>")
  for w in select * from public.crm_profiles where contact_id = p_dup and lead_id is null loop
    if not exists (select 1 from public.crm_profiles x where x.contact_id = p_target and x.lead_id is null and x.profile_type = w.profile_type) then
      update public.crm_profiles set contact_id = p_target where id = w.id;
    elsif not exists (select 1 from public.crm_profiles x where x.lead_id = p_lead) and w.profile_type = (case when l.kind = 'seller' then 'seller' else 'buyer' end) then
      update public.crm_profiles set contact_id = p_target, lead_id = p_lead where id = w.id;
    else
      -- (T2) each appended line reads on its own even once a save turns the line breaks into spaces: a dated label, a full stop at the end
      said := concat_ws('; ', 'motivation ' || nullif(btrim(w.motivation), ''), 'timeframe ' || nullif(btrim(w.timeframe), ''), 'price hopes $' || to_char(w.price_expectation, 'FM999,999,999'),
        'price from $' || to_char(w.price_min, 'FM999,999,999'), 'price to $' || to_char(w.price_max, 'FM999,999,999'), 'areas ' || nullif(array_to_string(w.suburbs, ', '), ''),
        'bedrooms at least ' || w.bedrooms_min, 'note ' || nullif(btrim(coalesce(nullif(w.criteria->>'note', ''), w.notes, '')), ''));
      if coalesce(said, '') <> '' then
        update public.crm_contacts set notes = concat_ws(E'\n', nullif(notes, ''), 'From the record joined on ' || dt || ', what they want as a ' || w.profile_type || ': ' || rtrim(said, '. ') || '.') where id = p_target;
      end if;
    end if;
  end loop;
  -- the goal-level wants of goals no longer theirs are already the goal's (moved above with each goal)
  -- the people around them, both ways (never pointing at the kept person themself, never repeating one already there)
  update public.crm_relationships r set from_contact_id = p_target where r.from_contact_id = p_dup and r.to_contact_id <> p_target
     and not exists (select 1 from public.crm_relationships x where x.from_contact_id = p_target and x.to_contact_id = r.to_contact_id and x.relationship = r.relationship);
  update public.crm_relationships r set to_contact_id = p_target where r.to_contact_id = p_dup and r.from_contact_id <> p_target
     and not exists (select 1 from public.crm_relationships x where x.to_contact_id = p_target and x.from_contact_id = r.from_contact_id and x.relationship = r.relationship);
  -- notes: appended under a dated line, never overwritten
  update public.crm_contacts t2 set notes = concat_ws(E'\n', nullif(t2.notes, ''), 'From the record joined on ' || dt || ', their notes: ' || rtrim(btrim(d2.notes), '. ') || '.')
    from public.crm_contacts d2 where t2.id = p_target and d2.id = p_dup and coalesce(btrim(d2.notes), '') <> '';
  -- tags: the union
  insert into public.crm_contact_tags (contact_id, tag_id) select p_target, x.tag_id from public.crm_contact_tags x where x.contact_id = p_dup on conflict do nothing;
  -- places they own that Tim typed from Relab (the resolve then ends the duplicate's links)
  insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, notes, source)
  select p_target, x.property_id, x.role, x.is_current, x.started_on, x.ended_on, x.notes, x.source from public.crm_property_links x where x.contact_id = p_dup and x.source = 'relab_tim'
  on conflict (contact_id, property_id, role) do nothing;
  -- touches, steps and "told you about it" anywhere else
  update public.crm_communication_links x set contact_id = p_target where x.contact_id = p_dup
     and not exists (select 1 from public.crm_communication_links y where y.communication_id = x.communication_id and y.contact_id = p_target
                      and coalesce(y.property_id, '00000000-0000-0000-0000-000000000000') = coalesce(x.property_id, '00000000-0000-0000-0000-000000000000') and y.role = x.role);
  update public.crm_tasks set contact_id = p_target where contact_id = p_dup;
  update public.leads set told_by_contact_id = p_target where told_by_contact_id = p_dup;
  -- the archived record says who it was joined to (its page links there)
  update public.crm_contacts set custom = coalesce(custom, '{}'::jsonb) || jsonb_build_object('joined_to', p_target) where id = p_dup;
end $$;

revoke all on function public.lead_people_put(uuid, uuid, text, boolean), public.lead_possible_same(uuid), public.lead_stamp_connected(uuid),
  public.lead_connect_person(uuid), public.lead_person_join(uuid, uuid, uuid) from public, anon, authenticated;

-- ───── quick capture and "Add a goal" (agent_lead_create from its live 060 body; lines added marked 061) ─────
-- quick capture: seller or buyer, a place or address (or a property Tim chose), a line of notes, a link, who told him, and optionally
-- the person. Saved at once; the council lookup and everything else come after. (060: with the phone's key, a repeat is the same lead.)
create or replace function public.agent_lead_create(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare k text := coalesce(p->>'kind', ''); pl text; ad text; pid uuid; lid uuid; matched boolean := false; made boolean := false; person jsonb := null;
  ck text := nullif(btrim(coalesce(p->>'client_key', '')), ''); again jsonb;   -- 060
  cid0 uuid;   -- 061
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  -- 060: a capture sent again with the same key (the phone never heard the first reply) is that lead, returned in the same shape with
  -- already_saved, and nothing is made or changed. Two sends of one key at once wait on the same lock, so the second sees the first.
  if ck is not null and ck !~ '^[A-Za-z0-9_-]{8,64}$' then raise exception 'That capture key is not right'; end if;   -- 060
  if ck is not null then perform pg_advisory_xact_lock(hashtext('lead-key:' || ck)); select jsonb_build_object('id', l.id, 'property_id', l.property_id, 'matched', l.property_id is not null, 'made', false, 'person', case when l.contact_id is null then null else jsonb_build_object('contact_id', l.contact_id, 'matched_by', 'record', 'doubt', null, 'kept_found', false) end, 'file', l.property_id is not null and not coalesce((select profile_only from public.properties where id = l.property_id), false), 'already_saved', true) into again from public.leads l where l.client_key = ck; end if;   -- 060
  if again is not null then return again; end if;   -- 060
  -- 061: "Add a goal" and "Start a lead": a goal for a person already on record, by their record (nothing retyped, no person_find)
  if nullif(p->>'contact_id', '') is not null then begin cid0 := (p->>'contact_id')::uuid; exception when others then raise exception 'Person not found'; end; end if;   -- 061
  if cid0 is not null and not exists (select 1 from public.crm_contacts where id = cid0 and archived_at is null) then raise exception 'Person not found'; end if;   -- 061
  begin   -- 060: everything below is undone if the key turns out to be taken (the unique index is the backstop)
  if k not in ('seller', 'buyer') then raise exception 'Choose seller or buyer'; end if;
  pl := public.lead_text(p, 'place', 300); ad := public.lead_addr(p->>'address');
  if cid0 is null then   -- 061: a goal for a known person needs nothing more (a seller's place may be "Address not known yet")
  if pl = '' and ad = '' and nullif(p->>'property_id', '') is null and public.lead_text(p, 'notes', 20000) = '' and public.lead_text(p, 'said', 4000) = ''
     and public.lead_text(p, 'link', 1000) = '' and coalesce(btrim(p->>'name'), '') = '' and coalesce(btrim(p->>'email'), '') = '' and coalesce(btrim(p->>'phone'), '') = ''
     and coalesce(btrim(p->>'social'), '') = '' then
    raise exception 'Add a place, a name, a link or a line of notes';
  end if;
  end if;   -- 061
  if k = 'seller' then
    if nullif(p->>'property_id', '') is not null then
      begin pid := (p->>'property_id')::uuid; exception when others then raise exception 'Property not found'; end;
      if not exists (select 1 from public.properties where id = pid) then raise exception 'Property not found'; end if;
      if public.property_is_removed(pid) then raise exception 'This property file is in Removed. Bring it back first'; end if;
      matched := true;
    else
      -- the same matching as the later save and the Appraisal and address flow: the same address written the same is that record; one
      -- written another way ("Rd" for "Road") is refused until Tim chooses it or says it is a different property
      if length(ad) >= 3 and not coalesce((p->>'different')::boolean, false)
         and not exists (select 1 from public.properties o where lower(public.lead_addr(o.address)) = lower(ad)) then
        select o.address into pl from public.properties o where o.address <> '' and public.appraisal_addr_same(o.address, ad) order by o.created_at limit 1;
        if pl is not null then raise exception 'That address looks like one on record as "%". Choose it, or say it is a different property', pl; end if;
        pl := public.lead_text(p, 'place', 300);
      end if;
      select x.property_id, x.made into pid, made from public.lead_property_for(ad) x;
      matched := not made;
    end if;
    if pl = '' then pl := coalesce(nullif((select address from public.properties where id = pid), ''), ad); end if;
  else
    if ad <> '' and pl = '' then pl := left(ad, 300); end if;
  end if;
  insert into public.leads (kind, place, property_id, came_from, link, told_by, said, notes)
  values (k, left(pl, 300), pid, public.lead_text(p, 'came_from', 200), public.lead_text(p, 'link', 1000), public.lead_text(p, 'told_by', 200),
          public.lead_text(p, 'said', 4000), public.lead_text(p, 'notes', 20000))
  returning id into lid;
  if ck is not null then update public.leads set client_key = ck where id = lid; end if;   -- 060
  -- Leads holds only what has no file yet: a lead at an address that is already a property file is "Now a property file" at once
  if pid is not null and not (select profile_only from public.properties where id = pid) then update public.leads set became_file_at = now() where id = lid; end if;
  if cid0 is not null then person := public.agent_lead_person(lid, jsonb_build_object('as', 'main', 'contact_id', cid0)); else   -- 061
  if coalesce(btrim(p->>'name'), '') <> '' or coalesce(btrim(p->>'email'), '') <> '' or coalesce(btrim(p->>'phone'), '') <> '' or coalesce(btrim(p->>'social'), '') <> '' then
    person := public.agent_lead_person(lid, jsonb_build_object('as', 'main', 'name', p->>'name', 'email', p->>'email', 'email_got', coalesce(p->>'email_got', 'given'),
      'email_where', p->>'email_where', 'phone', p->>'phone', 'phone_got', coalesce(p->>'phone_got', 'given'), 'phone_where', p->>'phone_where',
      'social', p->>'social', 'social_label', p->>'social_label', 'social_got', coalesce(p->>'social_got', p->>'email_got', 'given'), 'social_where', coalesce(p->>'social_where', p->>'email_where')));
  end if;
  end if;   -- 061
  -- 061: a new person who may be someone already on record (agent_lead_person checks it, review F2): the doubt waits on this lead for Tim's tap
  if person is not null and person->>'doubt' is not null then person := person || jsonb_build_object('doubt_contact', (select x.doubt_contact_id from public.person_links x where x.source = 'lead' and x.source_id = lid)); end if;   -- 061
  -- file: the place is already a property file (the page then keeps a screenshot off it and says where to add it)
  return jsonb_build_object('id', lid, 'property_id', pid, 'matched', matched, 'made', made, 'person', person,
    'file', pid is not null and not coalesce((select profile_only from public.properties where id = pid), false));
  exception when unique_violation then   -- 060
    if ck is not null then select jsonb_build_object('id', l.id, 'property_id', l.property_id, 'matched', l.property_id is not null, 'made', false, 'person', case when l.contact_id is null then null else jsonb_build_object('contact_id', l.contact_id, 'matched_by', 'record', 'doubt', null, 'kept_found', false) end, 'file', l.property_id is not null and not coalesce((select profile_only from public.properties where id = l.property_id), false), 'already_saved', true) into again from public.leads l where l.client_key = ck; end if;   -- 060
    if again is null then raise; end if;   -- 060
    return again;   -- 060
  end;   -- 060
end $$;

-- ───── the lead's own words; "use that record" (agent_lead_save from its live 059 body; lines added marked 061) ─────
-- the lead's own words and notes; a seller's address while its property is still a profile
create or replace function public.agent_lead_save(p_id uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare l public.leads; pr public.properties; a text; other public.properties; k0 text; k1 text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id for update;
  if l.id is null then raise exception 'Lead not found'; end if;
  if jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  update public.leads set
    place = case when p ? 'place' then public.lead_text(p, 'place', 300) else place end,
    came_from = case when p ? 'came_from' then public.lead_text(p, 'came_from', 200) else came_from end,
    link = case when p ? 'link' then public.lead_text(p, 'link', 1000) else link end,
    told_by = case when p ? 'told_by' then public.lead_text(p, 'told_by', 200) else told_by end,
    said = case when p ? 'said' then public.lead_text(p, 'said', 4000) else said end,
    notes = case when p ? 'notes' then public.lead_text(p, 'notes', 20000) else notes end
  where id = l.id;
  if p ? 'address' then
    if l.property_id is null then raise exception 'A buyer lead has no property address'; end if;
    select * into pr from public.properties where id = l.property_id for update;
    if not pr.profile_only then raise exception 'This property is a file now. Change its address on the property file'; end if;
    a := public.lead_addr(p->>'address');
    if a <> '' and length(a) < 3 then raise exception 'Add the address'; end if;
    if length(a) > 300 then raise exception 'That address is too long'; end if;
    if a <> '' then
      perform pg_advisory_xact_lock(hashtext('lw1-address:' || lower(a)));
      select * into other from public.properties o where o.id <> pr.id and (lower(public.lead_addr(o.address)) = lower(a) or public.appraisal_addr_same(o.address, a)) order by o.created_at limit 1;
      -- 061: a place that is not a property file (on your leads, or on someone's profile) is offered: "Use that record" (agent_lead_use_record)
      if other.id is not null and other.profile_only then raise exception 'That address is already on record as "%", a place that is not a property file. Use that record, so the place keeps one record', other.address; end if;   -- 061
      if other.id is not null then raise exception 'That address is already on record as "%". Close this lead and capture it again from that address, so the place keeps one record', other.address; end if;
    end if;
    k0 := public.sales_prop_key(pr.address); k1 := public.sales_prop_key(a);
    update public.properties set address = a where id = pr.id;
    -- place notes written from this lead move with its property; notes that were on the old address before (no lead_id) stay put
    if k0 is not null and k1 is not null and k0 <> k1 then update public.property_notes set prop_key = k1, updated_at = now() where lead_id = l.id and prop_key = k0; end if;
    if (select place from public.leads where id = l.id) = '' then update public.leads set place = left(a, 300) where id = l.id; end if;
  end if;
  return (select to_jsonb(x) from public.leads x where x.id = l.id);
end $$;

-- "Use that record" (Tim's tap after agent_lead_save named it): the lead is pointed at the place already on record at the address he
-- typed, so the place keeps one record. Only from a lead whose own place is still not a file and holds no photos, documents or profile
-- values of its own (those can't move), and only onto a place that is not a property file either (a file's address stays "Close this
-- lead and capture it again from that address", as 059 says). The lead's people, steps, touches and its own place notes go with it; its
-- old record, left with nothing on it, keeps no address so nothing matches it again.
create or replace function public.agent_lead_use_record(p_id uuid, p_property uuid, p_address text) returns jsonb language plpgsql security definer set search_path = public as $$
declare l public.leads; old public.properties; tg public.properties; a text := public.lead_addr(p_address); k0 text; k1 text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id for update;
  if l.id is null then raise exception 'Lead not found'; end if;
  if l.property_id is null then raise exception 'A buyer lead has no property address'; end if;
  select * into old from public.properties where id = l.property_id for update;
  if not old.profile_only then raise exception 'This property is a file now. Change its address on the property file'; end if;
  select * into tg from public.properties where id = p_property for update;
  if tg.id is null or tg.id = old.id then raise exception 'That record is not there now'; end if;
  if not tg.profile_only then raise exception 'That address is a property file. Close this lead and capture it again from that address, so the place keeps one record'; end if;
  if public.property_is_removed(tg.id) then raise exception 'That address is a property file in Removed'; end if;
  if length(a) < 3 or not (lower(public.lead_addr(tg.address)) = lower(a) or public.appraisal_addr_same(tg.address, a)) then raise exception 'That record is for another address'; end if;
  if exists (select 1 from public.property_documents d where d.property_id = old.id) then raise exception 'This lead''s place has its own photos or documents, so it keeps its own record. Close this lead and capture it again from that address'; end if;
  if exists (select 1 from public.property_fact_values f where f.property_id = old.id) then raise exception 'This lead''s place has its own profile, so it keeps its own record. Close this lead and capture it again from that address'; end if;
  if exists (select 1 from public.leads o where o.property_id = old.id and o.id <> l.id) then raise exception 'Another lead shares this place, so it keeps its own record'; end if;
  update public.leads set property_id = tg.id, place = case when place = '' or place = old.address then left(tg.address, 300) else place end where id = l.id;
  update public.person_links set property_id = tg.id, updated_at = now() where property_id = old.id and ((source = 'lead' and source_id = l.id) or (source = 'lead_person' and source_id in (select id from public.lead_people where lead_id = l.id)));
  -- the owner links this lead made go with it (a link a file ended stays ended)
  insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source)
  select o.contact_id, tg.id, 'owner', true, current_date, 'lead' from public.crm_property_links o
   where o.property_id = old.id and o.role = 'owner' and o.is_current and o.source = 'lead'
  on conflict (contact_id, property_id, role) do update set
    is_current = case when x.source = 'lead' then true else x.is_current end,
    ended_on = case when x.source = 'lead' then null else x.ended_on end;
  update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where property_id = old.id and source = 'lead';
  update public.crm_tasks set property_id = tg.id where lead_id = l.id and property_id = old.id;
  update public.crm_communication_links set property_id = tg.id where lead_id = l.id and property_id = old.id;
  k0 := public.sales_prop_key(old.address); k1 := public.sales_prop_key(tg.address);
  if k0 is not null and k1 is not null and k0 <> k1 then update public.property_notes set prop_key = k1, updated_at = now() where lead_id = l.id and prop_key = k0; end if;
  if old.address <> '' and not exists (select 1 from public.crm_property_links x where x.property_id = old.id and x.is_current) then update public.properties set address = '' where id = old.id; end if;
  return (select to_jsonb(x) from public.leads x where x.id = l.id);
end $$;

-- ───── a person on a lead (agent_lead_person from its live 059 body; lines added marked 061) ─────
-- a person on a lead: the person to connect with ('main'), another owner ('owner'), who told him ('told_by'), or someone around the
-- main person (partner, family, referred_by, lawyer, neighbour, friend, other). Found or made through the LW0 matching (person_find);
-- a person made here is a lead until Tim connects. Never written to property_people, prelistings or agreement_people.
create or replace function public.agent_lead_person(p_id uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare l public.leads; a text := coalesce(p->>'as', ''); cid uuid; mb text; dbt text; dc uuid; nm text; em text; ph text; so text; ofc uuid; kf boolean := false; fnd uuid[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id for update;
  if l.id is null then raise exception 'Lead not found'; end if;
  if a not in ('main', 'owner', 'told_by', 'partner', 'family', 'referred_by', 'lawyer', 'neighbour', 'friend', 'other') then raise exception 'Say who this person is'; end if;
  if a = 'owner' and l.property_id is null then raise exception 'A buyer lead has no property to own'; end if;
  nm := public.lead_text(p, 'name', 200); em := lower(public.lead_text(p, 'email', 200)); ph := public.lead_text(p, 'phone', 40); so := public.lead_text(p, 'social', 300);
  if nullif(p->>'contact_id', '') is not null then
    begin cid := (p->>'contact_id')::uuid; exception when others then raise exception 'Person not found'; end;
    if not exists (select 1 from public.crm_contacts where id = cid and archived_at is null) then raise exception 'Person not found'; end if;
    mb := 'record';
  else
    if nm = '' and em = '' and ph = '' and so = '' then raise exception 'Add a name, an email, a number or where to message them'; end if;
    if em <> '' and em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Check the email address'; end if;
    if nm = '' and em = '' then
      -- only a number or a message handle: a person whose name isn't known yet (never named after the number); shown "Name not known"
      insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', '', 'lead', 'unknown', 'lead') returning id into cid;
      mb := 'new';
    else
      select x.contact_id, x.matched_by, x.doubt, x.doubt_contact into cid, mb, dbt, dc
        from public.person_find(nm, null, em, l.property_id, true, 'lead') x;
      if cid is null then raise exception 'Add a name or an email'; end if;
      -- a person known only by an email isn't named after it either
      if mb = 'new' then update public.crm_contacts set relationship = 'lead', display_name = case when nm = '' then '' else display_name end where id = cid; end if;
    end if;
  end if;
  -- an avenue sent that the person already has marked found keeps that mark; the page says so
  fnd := array(select x.id from public.crm_contact_methods x where x.contact_id = cid and x.got = 'found');
  if em <> '' then kf := public.lead_method(cid, 'email', em, null, coalesce(p->>'email_got', 'given'), p->>'email_where', null) = any(fnd); end if;
  if ph <> '' then kf := public.lead_method(cid, 'phone', ph, null, coalesce(p->>'phone_got', 'given'), p->>'phone_where', null) = any(fnd) or kf; end if;
  if so <> '' then kf := public.lead_method(cid, 'social', so, p->>'social_label', coalesce(p->>'social_got', 'given'), p->>'social_where', null) = any(fnd) or kf; end if;
  -- 061 (review F2): a new person made here, to connect with or as another owner, who may be someone already on record: the doubt waits for Tim's tap (never joined, never refused)
  if mb = 'new' and dbt is null and a in ('main', 'owner') then select x.contact_id, x.words into dc, dbt from public.lead_possible_same(cid) x; end if;   -- 061
  if a = 'main' then
    -- "the person to connect with instead": the first person's owner link from this lead ends, so they are no longer offered at the First
    -- visit or made a contact on connect (Tim adds them back as another owner if they still own it)
    if l.contact_id is not null and l.contact_id <> cid and l.property_id is not null then
      update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date)
       where contact_id = l.contact_id and property_id = l.property_id and role = 'owner' and source = 'lead';
    end if;
    -- 061: and they come off this lead's people (their own person_links row with them); the new person is on it, connect first
    if l.contact_id is not null and l.contact_id <> cid then delete from public.person_links where source = 'lead_person' and source_id in (select id from public.lead_people where lead_id = l.id and contact_id = l.contact_id); delete from public.lead_people where lead_id = l.id and contact_id = l.contact_id; end if;   -- 061
    perform public.lead_people_put(l.id, cid, null, true);   -- 061
    update public.leads set contact_id = cid where id = l.id;
    perform public.lead_stamp_connected(l.id);   -- 061 (re-review R2): a person already a contact makes the goal connected at once
    insert into public.person_links as x (contact_id, source, source_id, property_id, role, matched_by, doubt, doubt_contact_id)
    values (cid, 'lead', l.id, l.property_id, case when l.property_id is not null and coalesce((p->>'owner')::boolean, true) then 'owner' end, mb, dbt, dc)
    on conflict (source, source_id) do update set contact_id = excluded.contact_id, property_id = excluded.property_id, role = excluded.role,
      matched_by = excluded.matched_by, doubt = excluded.doubt, doubt_contact_id = excluded.doubt_contact_id, resolved_at = null, resolved_by = null, updated_at = now();
  end if;
  if a = 'owner' then perform public.lead_people_put(l.id, cid, 'co_owner', false); end if;   -- 061: another owner is on the lead too, selling together
  if a = 'owner' and dbt is not null then update public.person_links x set doubt = dbt, doubt_contact_id = dc, matched_by = mb, updated_at = now() from public.lead_people r where x.source = 'lead_person' and x.source_id = r.id and r.lead_id = l.id and r.contact_id = cid; end if;   -- 061
  if (a = 'main' and l.property_id is not null and coalesce((p->>'owner')::boolean, true)) or a = 'owner' then
    -- only a link that came from a lead is made or reopened here; a link a file ended (a former owner) stays ended
    insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source)
    values (cid, l.property_id, 'owner', true, current_date, 'lead')
    on conflict (contact_id, property_id, role) do update set
      is_current = case when x.source = 'lead' then true else x.is_current end,
      ended_on = case when x.source = 'lead' then null else x.ended_on end;
  end if;
  if a = 'told_by' then update public.leads set told_by_contact_id = cid where id = l.id; end if;
  if a not in ('main', 'owner', 'told_by') then
    ofc := coalesce(nullif(p->>'of_contact', '')::uuid, l.contact_id);
    if ofc is null then raise exception 'Add the person to connect with first'; end if;
    if ofc = cid then raise exception 'That is the same person'; end if;
    insert into public.crm_relationships (from_contact_id, to_contact_id, relationship, notes, started_on)
    values (ofc, cid, a, nullif(public.lead_text(p, 'note', 500), ''), current_date) on conflict (from_contact_id, to_contact_id, relationship) do nothing;
  end if;
  return jsonb_build_object('contact_id', cid, 'matched_by', mb, 'doubt', dbt, 'kept_found', kf);
end $$;

-- ───── people working together on one goal ─────
-- "Add someone and their part": a person already on record (p.contact_id) or new details (name, email, phone, message handle, each
-- given or found, through the same matching as agent_lead_person). A possible match waits on this person's row on the lead for Tim's
-- tap. The first person on a lead is the one to connect with first; p.connect_first makes anyone that.
create or replace function public.agent_lead_people_add(p_id uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare l public.leads; pt text := coalesce(p->>'part', ''); cid uuid; mb text; dbt text; dc uuid; nm text; em text; ph text; so text; kf boolean := false; fnd uuid[]; rid uuid; first boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id for update;
  if l.id is null then raise exception 'Lead not found'; end if;
  if jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  if pt not in ('owner', 'co_owner', 'buyer', 'co_buyer', 'developer', 'neighbour', 'family', 'adviser', 'other') then raise exception 'Choose their part'; end if;
  nm := public.lead_text(p, 'name', 200); em := lower(public.lead_text(p, 'email', 200)); ph := public.lead_text(p, 'phone', 40); so := public.lead_text(p, 'social', 300);
  if nullif(p->>'contact_id', '') is not null then
    begin cid := (p->>'contact_id')::uuid; exception when others then raise exception 'Person not found'; end;
    if not exists (select 1 from public.crm_contacts where id = cid and archived_at is null) then raise exception 'Person not found'; end if;
    mb := 'record';
  else
    if nm = '' and em = '' and ph = '' and so = '' then raise exception 'Add a name, an email, a number or where to message them'; end if;
    if em <> '' and em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Check the email address'; end if;
    if nm = '' and em = '' then
      insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', '', 'lead', 'unknown', 'lead') returning id into cid;
      mb := 'new';
    else
      select x.contact_id, x.matched_by, x.doubt, x.doubt_contact into cid, mb, dbt, dc from public.person_find(nm, null, em, l.property_id, true, 'lead') x;
      if cid is null then raise exception 'Add a name or an email'; end if;
      if mb = 'new' then update public.crm_contacts set relationship = 'lead', display_name = case when nm = '' then '' else display_name end where id = cid; end if;
    end if;
  end if;
  fnd := array(select x.id from public.crm_contact_methods x where x.contact_id = cid and x.got = 'found');
  if em <> '' then kf := public.lead_method(cid, 'email', em, null, coalesce(p->>'email_got', 'given'), p->>'email_where', null) = any(fnd); end if;
  if ph <> '' then kf := public.lead_method(cid, 'phone', ph, null, coalesce(p->>'phone_got', 'given'), p->>'phone_where', null) = any(fnd) or kf; end if;
  if so <> '' then kf := public.lead_method(cid, 'social', so, p->>'social_label', coalesce(p->>'social_got', 'given'), p->>'social_where', null) = any(fnd) or kf; end if;
  if mb = 'new' and dbt is null then select x.contact_id, x.words into dc, dbt from public.lead_possible_same(cid) x; end if;
  first := l.contact_id is null or coalesce((p->>'connect_first')::boolean, false);
  rid := public.lead_people_put(l.id, cid, pt, false);
  if dbt is not null then update public.person_links set doubt = dbt, doubt_contact_id = dc, matched_by = mb, updated_at = now() where source = 'lead_person' and source_id = rid; end if;
  if pt in ('owner', 'co_owner') and l.property_id is not null then
    insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source)
    values (cid, l.property_id, 'owner', true, current_date, 'lead')
    on conflict (contact_id, property_id, role) do update set
      is_current = case when x.source = 'lead' then true else x.is_current end,
      ended_on = case when x.source = 'lead' then null else x.ended_on end;
  end if;
  if first then perform public.agent_lead_people_set(l.id, cid, jsonb_build_object('connect_first', true)); end if;
  return jsonb_build_object('contact_id', cid, 'matched_by', mb, 'doubt', dbt, 'doubt_contact', dc, 'kept_found', kf, 'connect_first', first);
end $$;

-- one person on a goal: change their part, mark them the one to connect with first (leads.contact_id follows), or take them off the
-- goal (never the one to connect with first, never the last; their person record stays). Their relationship never changes here.
create or replace function public.agent_lead_people_set(p_id uuid, p_contact uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare l public.leads; r public.lead_people; pt text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id for update;
  if l.id is null then raise exception 'Lead not found'; end if;
  if jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  select * into r from public.lead_people where lead_id = l.id and contact_id = p_contact for update;
  if r.id is null then raise exception 'That person is not on this goal'; end if;
  if coalesce((p->>'remove')::boolean, false) then
    if r.connect_first then raise exception 'Mark someone else to connect with first, then take this person off'; end if;
    if not exists (select 1 from public.lead_people x where x.lead_id = l.id and x.id <> r.id) then raise exception 'They are the only person on this goal'; end if;
    delete from public.person_links where source = 'lead_person' and source_id = r.id;
    delete from public.lead_people where id = r.id;
    -- the owner link this lead made ends, unless another open goal at the same place still has them
    if l.property_id is not null and not exists (select 1 from public.lead_people x join public.leads o on o.id = x.lead_id where x.contact_id = p_contact and o.property_id = l.property_id and o.status = 'open') then
      update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = p_contact and property_id = l.property_id and role = 'owner' and source = 'lead';
    end if;
    return jsonb_build_object('removed', p_contact);
  end if;
  if p ? 'part' then
    pt := coalesce(p->>'part', '');
    if pt not in ('owner', 'co_owner', 'buyer', 'co_buyer', 'developer', 'neighbour', 'family', 'adviser', 'other') then raise exception 'Choose their part'; end if;
    update public.lead_people set part = pt where id = r.id;
    if pt in ('owner', 'co_owner') and l.property_id is not null then
      insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source)
      values (p_contact, l.property_id, 'owner', true, current_date, 'lead')
      on conflict (contact_id, property_id, role) do update set
        is_current = case when x.source = 'lead' then true else x.is_current end,
        ended_on = case when x.source = 'lead' then null else x.ended_on end;
    end if;
  end if;
  if coalesce((p->>'connect_first')::boolean, false) and not r.connect_first then
    if exists (select 1 from public.person_links x where x.source = 'lead' and x.source_id = l.id and x.doubt is not null) then raise exception 'Answer "Same person?" on this goal first'; end if;
    perform public.lead_people_put(l.id, p_contact, null, true);
    update public.leads set contact_id = p_contact where id = l.id;
    -- (review F5, R2, R4) the goal is connected exactly while its person to connect with first is a contact, from the day they became one
    perform public.lead_stamp_connected(l.id);
    insert into public.person_links as x (contact_id, source, source_id, property_id, role, matched_by)
    values (p_contact, 'lead', l.id, l.property_id, case when l.property_id is not null and (select part from public.lead_people where id = r.id) in ('owner', 'co_owner') then 'owner' end, 'record')
    on conflict (source, source_id) do update set contact_id = excluded.contact_id, property_id = excluded.property_id, role = excluded.role,
      matched_by = excluded.matched_by, doubt = null, doubt_contact_id = null, updated_at = now();
  end if;
  return (select to_jsonb(x) from public.lead_people x where x.id = r.id);
end $$;


-- ───── each goal's own "what they want" (review F4) ─────
-- a seller goal: motivation, timeframe, price hopes and a note; a buyer goal: price range, areas, bedrooms and a wish-list. Saved on the
-- goal (crm_profiles.lead_id), with no property, so it never becomes a property's answers. Never touches another goal's or the person's own.
create or replace function public.agent_lead_want(p_id uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare l public.leads; t text; pid uuid; sub text[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id for update;
  if l.id is null then raise exception 'Lead not found'; end if;
  if jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  if l.contact_id is null then raise exception 'Add the person first'; end if;
  t := case when l.kind = 'seller' then 'seller' else 'buyer' end;
  select array_agg(btrim(x)) into sub from jsonb_array_elements_text(case when jsonb_typeof(p->'suburbs') = 'array' then p->'suburbs' else '[]'::jsonb end) x where btrim(x) <> '';
  if coalesce(array_length(sub, 1), 0) > 30 then raise exception 'Too many areas'; end if;
  select id into pid from public.crm_profiles where lead_id = l.id for update;
  if pid is null then insert into public.crm_profiles (contact_id, profile_type, source, property_id, lead_id) values (l.contact_id, t, 'lead', null, l.id) returning id into pid; end if;
  update public.crm_profiles set
    profile_type = t,
    motivation = case when t = 'seller' then nullif(public.lead_text(p, 'motivation', 1000), '') end,
    timeframe = case when t = 'seller' then nullif(public.lead_text(p, 'timeframe', 200), '') end,
    price_expectation = case when t = 'seller' and coalesce(p->>'price_expectation', '') ~ '^[0-9]{1,9}$' then (p->>'price_expectation')::numeric end,
    price_min = case when t = 'buyer' and coalesce(p->>'price_min', '') ~ '^[0-9]{1,9}$' then (p->>'price_min')::numeric end,
    price_max = case when t = 'buyer' and coalesce(p->>'price_max', '') ~ '^[0-9]{1,9}$' then (p->>'price_max')::numeric end,
    bedrooms_min = case when t = 'buyer' and coalesce(p->>'bedrooms_min', '') ~ '^[0-9]{1,2}$' then (p->>'bedrooms_min')::int end,
    suburbs = case when t = 'buyer' then coalesce(sub, '{}') else '{}' end,
    criteria = case when t = 'buyer' then jsonb_build_object('note', public.lead_text(p, 'note', 2000)) else '{}'::jsonb end,
    notes = case when t = 'seller' then nullif(public.lead_text(p, 'note', 2000), '') end,
    property_id = null
  where id = pid;
  return public.lead_want_json(l.id);
end $$;

-- ───── the person's own want (agent_contact_save from its live 059 body; one line added marked 061) ─────
create or replace function public.agent_contact_save(p_contact uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.crm_contacts; w jsonb := p->'want'; t text; pid uuid; sub text[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into c from public.crm_contacts where id = p_contact for update;
  if c.id is null or c.archived_at is not null then raise exception 'Person not found'; end if;
  if jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  if p ? 'name' and public.lead_text(p, 'name', 200) = '' then raise exception 'Add their name'; end if;
  -- 061 (T2): notes a "Same person" join made longer than the limit can always be saved again or shortened, never grown past what is stored
  if p ? 'notes' and length(btrim(regexp_replace(coalesce(p->>'notes', ''), '[[:cntrl:]]', ' ', 'g'))) > 20000 and length(btrim(regexp_replace(coalesce(p->>'notes', ''), '[[:cntrl:]]', ' ', 'g'))) <= length(coalesce(c.notes, '')) then update public.crm_contacts set notes = btrim(regexp_replace(p->>'notes', '[[:cntrl:]]', ' ', 'g')) where id = c.id; p := p - 'notes'; end if;   -- 061
  update public.crm_contacts set
    display_name = case when p ? 'name' then public.lead_text(p, 'name', 200) else display_name end,
    notes = case when p ? 'notes' then nullif(public.lead_text(p, 'notes', 20000), '') else notes end
  where id = c.id;
  if jsonb_typeof(w) = 'object' then
    t := coalesce(w->>'type', '');
    if t not in ('seller', 'buyer') then raise exception 'Say whether this is what they want to sell or to buy'; end if;
    select array_agg(btrim(x)) into sub from jsonb_array_elements_text(case when jsonb_typeof(w->'suburbs') = 'array' then w->'suburbs' else '[]'::jsonb end) x where btrim(x) <> '';
    if coalesce(array_length(sub, 1), 0) > 30 then raise exception 'Too many areas'; end if;
    select id into pid from public.crm_profiles where contact_id = c.id and profile_type = t and source = 'lead' order by created_at limit 1;
    select id into pid from public.crm_profiles where contact_id = c.id and profile_type = t and source = 'lead' and lead_id is null order by created_at limit 1;   -- 061: the person's own want, never a goal's (review F4)
    if pid is null then
      insert into public.crm_profiles (contact_id, profile_type, source, property_id) values (c.id, t, 'lead', null) returning id into pid;
    end if;
    update public.crm_profiles set
      motivation = case when t = 'seller' then nullif(public.lead_text(w, 'motivation', 1000), '') end,
      timeframe = case when t = 'seller' then nullif(public.lead_text(w, 'timeframe', 200), '') end,
      price_expectation = case when t = 'seller' and coalesce(w->>'price_expectation', '') ~ '^[0-9]{1,9}$' then (w->>'price_expectation')::numeric end,
      price_min = case when t = 'buyer' and coalesce(w->>'price_min', '') ~ '^[0-9]{1,9}$' then (w->>'price_min')::numeric end,
      price_max = case when t = 'buyer' and coalesce(w->>'price_max', '') ~ '^[0-9]{1,9}$' then (w->>'price_max')::numeric end,
      bedrooms_min = case when t = 'buyer' and coalesce(w->>'bedrooms_min', '') ~ '^[0-9]{1,2}$' then (w->>'bedrooms_min')::int end,
      suburbs = case when t = 'buyer' then coalesce(sub, '{}') else '{}' end,
      criteria = case when t = 'buyer' then jsonb_build_object('note', public.lead_text(w, 'note', 2000)) else '{}'::jsonb end,
      notes = case when t = 'seller' then nullif(public.lead_text(w, 'note', 2000), '') end,
      property_id = null
    where id = pid;
  end if;
  return (select to_jsonb(x) - 'custom' - 'external_ids' from public.crm_contacts x where x.id = c.id);
end $$;

-- ───── reopening a goal (agent_lead_reopen from its live 059 body; lines added marked 061) ─────
-- close with a reason (kept under Closed), and reopen
create or replace function public.agent_lead_reopen(p_id uuid) returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  -- 061 (review F6): no open goal with a person who can't be opened or connected
  if exists (select 1 from public.lead_people x join public.crm_contacts c on c.id = x.contact_id where x.lead_id = p_id and c.archived_at is not null) then raise exception 'Bring % back from Archived first', (select coalesce(nullif(c.display_name, ''), c.legal_name, 'this person') from public.lead_people x join public.crm_contacts c on c.id = x.contact_id where x.lead_id = p_id and c.archived_at is not null order by x.connect_first desc limit 1); end if;   -- 061
  update public.leads set status = 'open', closed_at = null, closed_reason = null, closed_note = '' where id = p_id and status = 'closed';
  if not found then raise exception 'Lead not found, or not closed'; end if;
  perform public.lead_stamp_connected(p_id);   -- 061 (T1): reopened with a person to connect with first who is a contact: connected
  return (select to_jsonb(x) from public.leads x where x.id = p_id);
end $$;

-- ───── a touch, with whom (agent_lead_touch from its live 059 body; lines added marked 061) ─────
-- one touch in one tap: the channel, when (now unless he says), and a line of words if he wants. Nothing is sent.
create or replace function public.agent_lead_touch(p_id uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare l public.leads; ch text := coalesce(p->>'channel', ''); at timestamptz := now(); cid uuid;
  who uuid;   -- 061
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id;
  if l.id is null then raise exception 'Lead not found'; end if;
  -- 061: with whom: one of this goal's people (by default the person to connect with first); logged once, it shows on all their goals
  if nullif(p->>'contact_id', '') is not null then begin who := (p->>'contact_id')::uuid; exception when others then raise exception 'That person is not on this goal'; end; end if;   -- 061
  if who is not null and who is distinct from l.contact_id and not exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = who) then raise exception 'That person is not on this goal'; end if;   -- 061
  l.contact_id := coalesce(who, l.contact_id);   -- 061
  if ch not in ('call', 'letter', 'door_knock', 'direct_message', 'sighting', 'meeting', 'email', 'sms', 'note', 'other') then raise exception 'Choose how'; end if;
  if coalesce(p->>'at', '') <> '' then
    begin at := (p->>'at')::timestamptz; exception when others then raise exception 'Check the date'; end;
    if at > now() + interval '1 day' then raise exception 'That date is in the future'; end if;
  end if;
  if l.contact_id is null and l.property_id is null then raise exception 'Add the person first, then log the touch'; end if;
  insert into public.crm_communications (channel, direction, occurred_at, summary, source)
  values (ch, case when ch in ('sighting', 'note') then 'internal' else coalesce(nullif(p->>'direction', ''), 'out') end, at, nullif(public.lead_text(p, 'summary', 2000), ''), 'lead')
  returning id into cid;
  insert into public.crm_communication_links (communication_id, contact_id, property_id, role, matched_by, lead_id)
  values (cid, l.contact_id, l.property_id, 'about', 'manual', l.id);
  if l.contact_id is not null and ch not in ('sighting', 'note') then
    update public.crm_contacts set last_contacted_at = greatest(coalesce(last_contacted_at, at), at) where id = l.contact_id;
  end if;
  return (select to_jsonb(x) from public.crm_communications x where x.id = cid);
end $$;

-- ───── connecting is about the person ─────
-- "I've connected" on a person: they go lead to contact, dormant, and every open goal they are on is marked connected. Nobody else on
-- those goals changes.
create or replace function public.agent_person_connect(p_contact uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not exists (select 1 from public.crm_contacts where id = p_contact and archived_at is null) then raise exception 'Person not found'; end if;
  n := public.lead_connect_person(p_contact);
  return (select jsonb_build_object('contact_id', c.id, 'relationship', c.relationship, 'temperature', c.temperature, 'goals', n) from public.crm_contacts c where c.id = p_contact);
end $$;
-- lead to contact from a lead's page (the live page's button until the new page is out): only the person to connect with first, through
-- the same code; the lead's other people stay as they are
create or replace function public.agent_lead_connect(p_id uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare l public.leads;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id for update;
  if l.id is null then raise exception 'Lead not found'; end if;
  if l.contact_id is null then raise exception 'Add the person you connected with first'; end if;
  update public.leads set connected_at = coalesce(connected_at, now()) where id = l.id;
  perform public.lead_connect_person(l.contact_id);
  return (select to_jsonb(x) from public.leads x where x.id = l.id);
end $$;

-- ───── archive and bring back a person ─────
-- only someone on no property file, agreement, offer, Questions before we meet, lawyer link, Quiet List record or AML file, with no open
-- goal. The record's own archive mark; nothing is deleted.
create or replace function public.agent_person_archive(p_contact uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.crm_contacts; src text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into c from public.crm_contacts where id = p_contact for update;
  if c.id is null then raise exception 'Person not found'; end if;
  if c.archived_at is not null then raise exception 'Already archived'; end if;
  select x.source into src from public.person_links x where x.contact_id = c.id and x.source not in ('lead', 'lead_person') order by x.created_at limit 1;
  if src is not null then raise exception '%', case src when 'property_people' then 'They are on a property file, so they stay' when 'agreement_people' then 'They are on an agreement, so they stay'
    when 'offer_signer' then 'They are on an offer, so they stay' when 'prelisting' then 'They are on a Questions before we meet, so they stay' when 'lawyer_link' then 'They are a lawyer on a file, so they stay'
    else 'They are on The Quiet List, so they stay' end; end if;
  if exists (select 1 from public.property_people x where x.contact_id = c.id) then raise exception 'They are on a property file, so they stay'; end if;
  if exists (select 1 from public.crm_property_links x join public.properties pr on pr.id = x.property_id where x.contact_id = c.id and x.is_current and not pr.profile_only) then raise exception 'They are on a property file, so they stay'; end if;
  if exists (select 1 from public.aml_files x where x.contact_id = c.id) then raise exception 'They have an AML file, so they stay'; end if;
  if exists (select 1 from public.leads l where l.status = 'open' and l.became_file_at is null and (l.contact_id = c.id or l.id in (select lp.lead_id from public.lead_people lp where lp.contact_id = c.id))) then
    raise exception 'They have an open goal. Close it first'; end if;
  if exists (select 1 from public.leads l where l.status = 'open' and l.told_by_contact_id = c.id) then raise exception 'They told you about an open lead, so they stay'; end if;
  update public.crm_contacts set archived_at = now(), status = 'archived', archived_by = left(coalesce(auth.jwt()->>'email', 'agent'), 254) where id = c.id;
  return (select jsonb_build_object('id', x.id, 'archived_at', x.archived_at) from public.crm_contacts x where x.id = c.id);
end $$;
create or replace function public.agent_person_restore(p_contact uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.crm_contacts;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into c from public.crm_contacts where id = p_contact for update;
  if c.id is null then raise exception 'Person not found'; end if;
  if c.archived_at is null then raise exception 'They are not archived'; end if;
  if c.archived_by is null then raise exception 'This record was joined to another person, so it stays archived'; end if;
  update public.crm_contacts set archived_at = null, archived_by = null, status = case when status = 'archived' then 'active' else status end where id = c.id;
  return (select jsonb_build_object('id', x.id, 'archived_at', x.archived_at) from public.crm_contacts x where x.id = c.id);
end $$;
-- People's "Archived" fold: the people Tim archived himself
create or replace function public.agent_people_archived() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'relationship', c.relationship,
      'archived_at', c.archived_at) order by c.archived_at desc), '[]'::jsonb) from public.crm_contacts c where c.archived_at is not null and c.archived_by is not null);
end $$;

-- ───── reading (Tim only; every field before is kept, and fields are added) ─────
-- one goal in a list: its people with their parts and the doubts waiting on its people
create or replace function public.lead_people_json(p_lead uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('contact_id', c.id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'part', lp.part,
      'connect_first', lp.connect_first, 'relationship', c.relationship, 'archived', c.archived_at is not null) order by lp.connect_first desc, lp.created_at), '[]'::jsonb)
    from public.lead_people lp join public.crm_contacts c on c.id = lp.contact_id where lp.lead_id = p_lead;
$$;
create or replace function public.lead_doubts_json(p_lead uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('link_id', x.id, 'contact_id', x.contact_id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'doubt', x.doubt,
      'other_id', x.doubt_contact_id, 'other_name', coalesce(nullif(o.display_name, ''), o.legal_name, o.preferred_name, '')) order by x.created_at), '[]'::jsonb)
    from public.person_links x join public.crm_contacts c on c.id = x.contact_id left join public.crm_contacts o on o.id = x.doubt_contact_id
   where x.doubt is not null and ((x.source = 'lead' and x.source_id = p_lead) or (x.source = 'lead_person' and x.source_id in (select lp.id from public.lead_people lp where lp.lead_id = p_lead)));
$$;
create or replace function public.lead_want_json(p_lead uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', w.id, 'type', w.profile_type, 'motivation', w.motivation, 'timeframe', w.timeframe, 'price_expectation', w.price_expectation,
      'price_min', w.price_min, 'price_max', w.price_max, 'suburbs', w.suburbs, 'bedrooms_min', w.bedrooms_min, 'note', coalesce(w.criteria->>'note', w.notes))
    from public.crm_profiles w where w.lead_id = p_lead;
$$;
revoke all on function public.lead_people_json(uuid), public.lead_doubts_json(uuid), public.lead_want_json(uuid) from public, anon, authenticated;

create or replace function public.agent_leads() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'status', l.status, 'place', l.place, 'property_id', l.property_id,
      'address', p.address, 'profile_only', p.profile_only, 'contact_id', l.contact_id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'connected_at', l.connected_at,
      'lockedon_added_at', l.lockedon_added_at, 'became_file_at', l.became_file_at, 'closed_at', l.closed_at, 'closed_reason', l.closed_reason,
      'created_at', l.created_at, 'updated_at', l.updated_at,
      'step', (select jsonb_build_object('id', t.id, 'title', t.title, 'due_at', t.due_at) from public.crm_tasks t where t.lead_id = l.id and t.done_at is null))
      -- 061: the person's relationship (the Connected mark), the goal's people with their parts, and any "Same person?" waiting on them
      || jsonb_build_object('relationship', c.relationship, 'people', public.lead_people_json(l.id), 'doubts', public.lead_doubts_json(l.id))
      order by l.created_at desc), '[]'::jsonb)
    from public.leads l left join public.properties p on p.id = l.property_id left join public.crm_contacts c on c.id = l.contact_id);
end $$;

create or replace function public.agent_lead_get(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare l public.leads; out jsonb; k text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id;
  if l.id is null then raise exception 'Lead not found'; end if;
  k := public.sales_prop_key((select address from public.properties where id = l.property_id));
  out := to_jsonb(l) || jsonb_build_object(
    'property', (select jsonb_build_object('id', p.id, 'address', p.address, 'profile_only', p.profile_only, 'stage', p.stage, 'title_ref', p.title_ref, 'found', p.found,
        'description', p.description) from public.properties p where p.id = l.property_id),
    'person', case when l.contact_id is not null then public.lead_person_json(l.contact_id) end,
    'told_by_person', case when l.told_by_contact_id is not null then (select jsonb_build_object('id', c.id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, '')) from public.crm_contacts c where c.id = l.told_by_contact_id) end,
    'owners', (select coalesce(jsonb_agg(public.lead_person_json(x.contact_id) || jsonb_build_object('link_id', x.id) order by x.created_at), '[]'::jsonb)
        from public.crm_property_links x where l.property_id is not null and x.property_id = l.property_id and x.role = 'owner' and x.is_current and x.contact_id is distinct from l.contact_id),
    'around', (select coalesce(jsonb_agg(public.lead_person_json(r.to_contact_id) || jsonb_build_object('relationship_id', r.id, 'as', r.relationship) order by r.created_at), '[]'::jsonb)
        from public.crm_relationships r join public.crm_contacts o on o.id = r.to_contact_id and o.archived_at is null where r.from_contact_id = l.contact_id),
    -- 061: a touch is logged once on a person and shows on all their goals: this goal's own touches and every touch with any of its people
    'touches', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'channel', m.channel, 'direction', m.direction, 'occurred_at', m.occurred_at, 'summary', m.summary,
        'contact_id', (select x.contact_id from public.crm_communication_links x where x.communication_id = m.id and x.contact_id is not null order by (x.lead_id = l.id) desc nulls last, x.created_at limit 1),
        'lead_id', (select x.lead_id from public.crm_communication_links x where x.communication_id = m.id and x.lead_id is not null order by x.created_at limit 1)) order by m.occurred_at desc), '[]'::jsonb)
        from public.crm_communications m where exists (select 1 from public.crm_communication_links x where x.communication_id = m.id and (x.lead_id = l.id
          or x.contact_id in (select lp.contact_id from public.lead_people lp where lp.lead_id = l.id) or x.contact_id = l.contact_id))),
    'steps', (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'title', t.title, 'due_at', t.due_at, 'done_at', t.done_at) order by t.done_at desc nulls first, t.created_at desc), '[]'::jsonb)
        from public.crm_tasks t where t.lead_id = l.id),
    'place_notes', (select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'body', n.body, 'created_at', n.created_at) order by n.created_at desc), '[]'::jsonb)
        from public.property_notes n where k is not null and n.prop_key = k and n.removed_at is null),
    'note_key', k,
    -- 061: the people on this goal with their parts, each one's lead or contact state, and any "Same person?" waiting
    'people', (select coalesce(jsonb_agg(public.lead_person_json(lp.contact_id) || jsonb_build_object('part', lp.part, 'connect_first', lp.connect_first, 'row_id', lp.id)
        order by lp.connect_first desc, lp.created_at), '[]'::jsonb) from public.lead_people lp where lp.lead_id = l.id),
    'doubts', public.lead_doubts_json(l.id),
    'want', public.lead_want_json(l.id));
  return out;
end $$;

create or replace function public.agent_person_get(p_contact uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare c public.crm_contacts;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into c from public.crm_contacts where id = p_contact;
  if c.id is null then raise exception 'Person not found'; end if;
  return public.lead_person_json(c.id) || jsonb_build_object('archived', c.archived_at is not null,
    'around', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'as', r.relationship, 'other_id', o.id, 'other_name', o.display_name, 'from_me', r.from_contact_id = c.id) order by r.created_at), '[]'::jsonb)
        from public.crm_relationships r join public.crm_contacts o on o.id = case when r.from_contact_id = c.id then r.to_contact_id else r.from_contact_id end
       where c.id in (r.from_contact_id, r.to_contact_id) and o.archived_at is null),
    'owns', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'property_id', x.property_id, 'address', p.address, 'profile_only', p.profile_only, 'role', x.role,
        'is_current', x.is_current, 'started_on', x.started_on, 'ended_on', x.ended_on, 'notes', x.notes, 'source', x.source, 'created_at', x.created_at,
        'removed', public.property_is_removed(p.id), 'lead_id', (select l.id from public.leads l where l.property_id = p.id order by l.created_at desc limit 1),
        -- 061: their own open goal at this place, if any ("Goal"); none: "Start a lead"
        'goal_id', (select l.id from public.leads l join public.lead_people lp on lp.lead_id = l.id and lp.contact_id = c.id where l.property_id = p.id and l.status = 'open' order by l.created_at desc limit 1))
        order by x.is_current desc, x.created_at), '[]'::jsonb)
        from public.crm_property_links x join public.properties p on p.id = x.property_id where x.contact_id = c.id and x.role = 'owner' and not public.property_is_removed(p.id)),
    'wants', (select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'type', w.profile_type, 'motivation', w.motivation, 'timeframe', w.timeframe, 'price_expectation', w.price_expectation,
        'price_min', w.price_min, 'price_max', w.price_max, 'suburbs', w.suburbs, 'bedrooms_min', w.bedrooms_min, 'note', coalesce(w.criteria->>'note', w.notes), 'source', w.source)
        order by w.profile_type), '[]'::jsonb) from public.crm_profiles w where w.contact_id = c.id and w.status = 'active' and w.lead_id is null),
    'touches', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'channel', m.channel, 'direction', m.direction, 'occurred_at', m.occurred_at, 'summary', m.summary) order by m.occurred_at desc), '[]'::jsonb)
        from public.crm_communications m where exists (select 1 from public.crm_communication_links x where x.communication_id = m.id and x.contact_id = c.id)),
    'leads', (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'place', l.place, 'status', l.status, 'connected_at', l.connected_at, 'became_file_at', l.became_file_at,
        'property_id', l.property_id) order by l.created_at desc), '[]'::jsonb) from public.leads l where l.contact_id = c.id or l.told_by_contact_id = c.id),
    -- 061: their goals, every lead they are on (open first), each with its place, next step, state, their part and the others on it
    'goals', (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'place', l.place, 'status', l.status, 'property_id', l.property_id, 'address', pr.address,
        'connected_at', l.connected_at, 'became_file_at', l.became_file_at, 'closed_reason', l.closed_reason, 'part', lp.part, 'connect_first', lp.connect_first, 'created_at', l.created_at,
        'step', (select jsonb_build_object('id', t.id, 'title', t.title, 'due_at', t.due_at) from public.crm_tasks t where t.lead_id = l.id and t.done_at is null),
        'want', public.lead_want_json(l.id),
        'others', (select coalesce(jsonb_agg(jsonb_build_object('contact_id', o.id, 'name', coalesce(nullif(o.display_name, ''), o.legal_name, o.preferred_name, ''), 'part', q.part, 'connect_first', q.connect_first) order by q.connect_first desc, q.created_at), '[]'::jsonb)
            from public.lead_people q join public.crm_contacts o on o.id = q.contact_id where q.lead_id = l.id and q.contact_id <> c.id))
        order by (l.status = 'open' and l.became_file_at is null) desc, l.created_at), '[]'::jsonb)
        from public.leads l join public.lead_people lp on lp.lead_id = l.id and lp.contact_id = c.id left join public.properties pr on pr.id = l.property_id),
    'archived_by_you', c.archived_by is not null,
    -- (review F1) a record joined to another person says who, and the page links there
    'joined_to', (select jsonb_build_object('id', j.id, 'name', coalesce(nullif(j.display_name, ''), j.legal_name, j.preferred_name, '')) from public.crm_contacts j where j.id::text = c.custom->>'joined_to'));
end $$;

-- the First visit's "Who's here": EVERY person on the open leads for this property (061: each with their part), to add with a tap (the
-- name, a phone, and an email only if it was given; a found email is never carried). Their own person_links row on this property is
-- how the First visit files them by their existing record.
create or replace function public.agent_lead_people_for(p_property uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('contact_id', c.id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''),
      'email', (select m.value from public.crm_contact_methods m where m.contact_id = c.id and m.kind = 'email' and m.got is distinct from 'found' and m.opted_out_at is null order by m.is_primary desc, m.created_at limit 1),
      'phone', (select m.value from public.crm_contact_methods m where m.contact_id = c.id and m.kind in ('mobile', 'phone') order by m.is_primary desc, m.created_at limit 1),
      'lead_id', q.lead_id, 'part', q.part) order by q.first), '[]'::jsonb)
    from (select y.contact_id, min(y.lead_id::text)::uuid lead_id, min(y.at) first, min(y.part) filter (where y.part is not null) part from (
            select x.contact_id, l.id lead_id, x.created_at at, null::text part from public.leads l
              join public.crm_property_links x on x.property_id = l.property_id and x.role = 'owner' and x.is_current and x.source = 'lead'
             where l.property_id = p_property and l.status = 'open'
            union all
            select lp.contact_id, l.id, lp.created_at, lp.part from public.leads l join public.lead_people lp on lp.lead_id = l.id
             where l.property_id = p_property and l.status = 'open') y group by y.contact_id) q
    join public.crm_contacts c on c.id = q.contact_id where c.archived_at is null);
end $$;

-- ───── "Same person" on a lead's doubt (agent_person_link_resolve from its live 059 body; one branch added, marked 061) ─────
CREATE OR REPLACE FUNCTION public.agent_person_link_resolve(p_link uuid, p_same boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare l public.person_links; target uuid;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.person_links where id = p_link for update;
  if l.id is null then raise exception 'Not found'; end if;
  if l.doubt is null then raise exception 'Nothing to check here'; end if;
  if p_same then
    target := l.doubt_contact_id;
    if target is null then raise exception 'There is no other person to join this to'; end if;
    update public.person_links set contact_id = target, matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = auth.jwt()->>'email', updated_at = now() where id = l.id;
    insert into public.crm_contact_methods (contact_id, kind, label, value, value_norm, is_primary, opted_out_at, bounced_at, source, got, found_where, found_on)
      select target, m.kind, m.label, m.value, m.value_norm, false, m.opted_out_at, m.bounced_at, m.source, m.got, m.found_where, m.found_on from public.crm_contact_methods m where m.contact_id = l.contact_id
      on conflict (contact_id, kind, value_norm) do nothing;
    if l.source = 'property_people' then update public.property_people set contact_id = target where id = l.source_id and contact_id is not distinct from l.contact_id;
    elsif l.source = 'agreement_people' then update public.agreement_people set contact_id = target where id = l.source_id and signed_at is null and contact_id is not distinct from l.contact_id;
    elsif l.source = 'ql_listing' then update public.ql_listings set vendor_contact_id = target where id = l.source_id and vendor_contact_id is not distinct from l.contact_id;
    elsif l.source = 'prelisting' then update public.qa_answers set contact_id = target where source = 'questionnaire' and source_ref = l.source_id and contact_id is not distinct from l.contact_id;
    elsif l.source = 'ql_seller_lead' then update public.qa_answers set contact_id = target where source = 'quiet_list_seller_form' and source_ref = l.source_id and contact_id is not distinct from l.contact_id;
    elsif l.source in ('lead', 'lead_person') then perform public.lead_person_join(case when l.source = 'lead' then l.source_id else (select x.lead_id from public.lead_people x where x.id = l.source_id) end, l.contact_id, target);   -- 061
    end if;
    if l.property_id is not null and l.role is not null then
      insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, source) values (target, l.property_id, l.role, true, current_date, l.source)
      on conflict (contact_id, property_id, role) do update set is_current = true, ended_on = null;
      if not exists (select 1 from public.person_links x where x.contact_id = l.contact_id and x.property_id = l.property_id and x.role = l.role) then
        update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = l.contact_id and property_id = l.property_id and role = l.role;
      end if;
    end if;
    if not exists (select 1 from public.person_links where contact_id = l.contact_id) and not exists (select 1 from public.aml_files where contact_id = l.contact_id) then
      update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = l.contact_id;
      update public.crm_contacts set archived_at = now(), status = 'archived', notes = concat_ws(E'\n', notes, 'Joined to another record by Tim on ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY')) where id = l.contact_id;
    end if;
  else
    update public.person_links set matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = auth.jwt()->>'email', updated_at = now() where id = l.id;
  end if;
  return (select to_jsonb(x) from public.person_links x where x.id = l.id);
end $function$
;

-- ───── privileges: Tim's functions to signed-in users (each checks is_agent()); the helpers to nobody ─────
revoke all on function public.agent_lead_want(uuid, jsonb), public.agent_contact_save(uuid, jsonb), public.agent_lead_reopen(uuid), public.agent_lead_create(jsonb), public.agent_lead_save(uuid, jsonb), public.agent_lead_use_record(uuid, uuid, text), public.agent_lead_person(uuid, jsonb),
  public.agent_lead_people_add(uuid, jsonb), public.agent_lead_people_set(uuid, uuid, jsonb), public.agent_lead_touch(uuid, jsonb), public.agent_person_connect(uuid),
  public.agent_lead_connect(uuid), public.agent_person_archive(uuid), public.agent_person_restore(uuid), public.agent_people_archived(), public.agent_leads(),
  public.agent_lead_get(uuid), public.agent_person_get(uuid), public.agent_lead_people_for(uuid) from public, anon;
grant execute on function public.agent_lead_want(uuid, jsonb), public.agent_contact_save(uuid, jsonb), public.agent_lead_reopen(uuid), public.agent_lead_create(jsonb), public.agent_lead_save(uuid, jsonb), public.agent_lead_use_record(uuid, uuid, text), public.agent_lead_person(uuid, jsonb),
  public.agent_lead_people_add(uuid, jsonb), public.agent_lead_people_set(uuid, uuid, jsonb), public.agent_lead_touch(uuid, jsonb), public.agent_person_connect(uuid),
  public.agent_lead_connect(uuid), public.agent_person_archive(uuid), public.agent_person_restore(uuid), public.agent_people_archived(), public.agent_leads(),
  public.agent_lead_get(uuid), public.agent_person_get(uuid), public.agent_lead_people_for(uuid) to authenticated;
-- (agent_person_link_resolve keeps its own grants: create or replace leaves them as they are)
$mig$;

  -- every function is the file's; the seven replaced from live differ only by the lines marked 061
  for f in select * from jsonb_each_text($j${"lead_people_put":"c7ff0c17934c1cf3937f8a2b5d8146c3","lead_possible_same":"9e37938ed264efc077f4cf65725431e7","lead_stamp_connected":"587ce5265661839fe581af52edcbd3bb","lead_connect_person":"4cf310579c6e6a697ac5738c4cb753f0","lead_person_join":"77fdde55ccafb8c3c1425999c19740f5","agent_lead_create":"c801a33c2398f894aaf899cf268d1eae","agent_lead_save":"e21127acedcc5f5e1b93acfd60c37bdd","agent_lead_use_record":"6d5f14841e167080de2ed29b35a55461","agent_lead_person":"5f8e7d706550b3d9b28186c055897be1","agent_lead_people_add":"a9385f8f7c205b38abc389a48e2a21d7","agent_lead_people_set":"e4d5ceb52c78f27513572794229614fa","agent_lead_want":"a13acbdfc9e480f78add42024625e1d6","agent_contact_save":"65f2ffd74ad9e62ee612e122ae641ebb","agent_lead_reopen":"682168a480c573164909ff246938cb0c","agent_lead_touch":"5970068246f5c2c5c9dce8b62af25560","agent_person_connect":"fe68eebcbf7bfb7623187ded42780b88","agent_lead_connect":"fedd59d065135e7c563d6b202b838de2","agent_person_archive":"c7cef193fa13420bbb3bdc8367c47fe6","agent_person_restore":"98a325a7412e63a06edad768ee585425","agent_people_archived":"e0b1fc64f567ec885236360b54e3a7ad","lead_people_json":"d2aa4dfd913a2d680c5f081a32b8399b","lead_doubts_json":"429da250d8880c782112e8830530c773","lead_want_json":"2491f859e2b952efc51df3ec07e9d964","agent_leads":"6f1dde3227a20037a91b42d07f6ba6be","agent_lead_get":"4a5577a249e10b888a048b9368b8843c","agent_person_get":"35e24fb9f6020a7c9a853a6c05cf1361","agent_lead_people_for":"f1b07e4965cb384784fad9fd4ff1c336","agent_person_link_resolve":"2e06cd85272d11d6391d5f917f541a03"}$j$::jsonb) loop
    if (select md5(prosrc) from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname = f.key) is distinct from f.value then bad := bad || f.key || ' '; end if;
  end loop;
  if bad <> '' then out := out || 'NOT THE FILE''S: ' || bad || '; '; end if;
  for f in select * from jsonb_each_text($j${"agent_lead_create":"3364efa0c0736dc92c971e201350f76c","agent_lead_save":"bfdfc55fe1a47f4a2ab595d51b412c37","agent_lead_person":"45b140bfaad030136f62b66c6a13ba7d","agent_lead_touch":"ef69565e8cff9cec126be38e684071fb","agent_person_link_resolve":"68311f6f411be8da32f9901a4c6a101f","agent_contact_save":"f2d01781a970a4315d12c740b783f657","agent_lead_reopen":"a24d813b0d4baf99a88d84ab731a4783"}$j$::jsonb) loop
    if f.value <> (b0->>f.key) then out := out || upper(f.key) || ' CHANGED MORE THAN ITS 061 LINES; '; end if;
  end loop;
  select jsonb_object_agg(p.proname, md5(p.prosrc)) into b1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname like any (array['agent_lead%', 'agent_person%', 'agent_people%', 'agent_contact_save', 'person_find', 'person_link']);
  for f in select * from jsonb_each_text(b1) loop if (b0->>f.key) is distinct from f.value then chg := chg || f.key || ' ' || coalesce(left(b0->>f.key, 8), 'new') || '>' || left(f.value, 8) || ', '; end if; end loop;
  out := out || 'changed bodies: ' || chg || '; ';
  if b1->>'person_find' <> b0->>'person_find' or b1->>'person_link' <> b0->>'person_link' then out := out || 'PERSON_FIND OR PERSON_LINK CHANGED; '; end if;
  for f in select p.proname::text key, p.oid from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname in ('agent_person_connect', 'agent_lead_people_add', 'agent_lead_people_set',
      'agent_lead_use_record', 'agent_person_archive', 'agent_person_restore', 'agent_people_archived', 'agent_lead_want') loop
    if not (select prosecdef and proconfig = array['search_path=public'] and prosrc like '%if not public.is_agent() then raise exception%' from pg_proc where oid = f.oid)
       or has_function_privilege('anon', f.oid, 'execute') or not has_function_privilege('authenticated', f.oid, 'execute') then out := out || upper(f.key) || ' SECURITY WRONG; '; end if;
  end loop;
  if has_function_privilege('authenticated', 'public.lead_people_put(uuid,uuid,text,boolean)', 'execute') or has_function_privilege('authenticated', 'public.lead_person_join(uuid,uuid,uuid)', 'execute') then out := out || 'A HELPER IS OPEN; '; end if;
  if has_table_privilege('authenticated', 'public.lead_people', 'insert') or has_table_privilege('anon', 'public.lead_people', 'select') or not (select relrowsecurity from pg_class where oid = 'public.lead_people'::regclass) then out := out || 'LEAD_PEOPLE IS OPEN; '; end if;
  -- the backfill, and the counts after applying
  select count(*) into n from public.lead_people where connect_first;
  out := out || 'backfill ' || n || ' of ' || with0 || ' (lead_people rows ' || (select count(*) from public.lead_people) || ', lead_person links ' || (select count(*) from public.person_links) - pc0 || ', leads ' || (select count(*) from public.leads) - lc0 || ' and people ' || (select count(*) from public.crm_contacts) - cc0 || ' made); ';
  if n <> with0 or (select count(*) from public.person_links) - pc0 <> with0 or exists (select 1 from public.leads l where l.contact_id is not null and not exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = l.contact_id and x.connect_first)) then out := out || 'BACKFILL WRONG; '; end if;
  if (select md5(coalesce(string_agg(id::text || coalesce(doubt, '') || coalesce(doubt_contact_id::text, ''), ',' order by id), '')) from public.person_links where doubt is not null and source <> 'lead') <> dbt0 then out := out || 'A DOUBT NOT ON A LEAD CHANGED; '; end if;

  perform set_config('request.jwt.claims', json_build_object('email', 'owner.one@example.com', 'sub', '33333333-3333-3333-3333-333333333333', 'role', 'authenticated')::text, true);
  begin perform public.agent_person_connect(gen_random_uuid()); out := out || 'A STRANGER CONNECTED; '; exception when others then null; end;
  begin perform public.agent_lead_want(gen_random_uuid(), '{}'); out := out || 'A STRANGER SAVED A WANT; '; exception when others then null; end;
  perform set_config('request.jwt.claims', agent, true);

  -- 1. one person, several goals, one record; each goal keeps its own wants (F4)
  r := public.agent_lead_create('{"kind":"seller","address":"12 Goal Road, Brighton, Dunedin","name":"Mary Sample","phone":"021 555 0101"}'); l1 := (r->>'id')::uuid; mary := (r->'person'->>'contact_id')::uuid;
  n := (select count(*) from public.crm_contacts);
  l2 := (public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'place', 'Mosgiel', 'contact_id', mary))->>'id')::uuid;
  l3 := (public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'place', 'Roslyn', 'contact_id', mary))->>'id')::uuid;
  if (select count(*) from public.crm_contacts) <> n or (select count(*) from public.lead_people where contact_id = mary) <> 3 then out := out || 'TWO GOALS MADE A SECOND PERSON; '; end if;
  perform public.agent_contact_save(mary, '{"want":{"type":"buyer","price_max":"500000"}}');
  perform public.agent_lead_want(l2, '{"price_max":"700000","note":"Garage"}');
  perform public.agent_lead_want(l3, '{"price_max":"900000","note":"View"}');
  perform public.agent_lead_want(l1, '{"motivation":"Downsizing"}');
  if (select price_max from public.crm_profiles where lead_id = l2) <> 700000 or (select price_max from public.crm_profiles where lead_id = l3) <> 900000
     or (select price_max from public.crm_profiles where contact_id = mary and lead_id is null) <> 500000 or (public.agent_lead_get(l1)->'want'->>'motivation') <> 'Downsizing'
     or jsonb_array_length(public.agent_person_get(mary)->'wants') <> 1 then out := out || 'A GOAL''S WANTS TOUCHED ANOTHER''S; '; end if;
  perform public.agent_contact_save(mary, '{"want":{"type":"buyer","price_max":"550000"}}');
  if (select price_max from public.crm_profiles where lead_id = l2) <> 700000 then out := out || 'THE PERSON''S WANT CHANGED A GOAL''S; '; end if;
  if exists (select 1 from public.qa_answers a where a.source = 'seller_profile' and a.property_id is not null) then out := out || 'A WANT REACHED A PROPERTY''S ANSWERS; '; end if;
  -- a touch from one goal shows on the others and once on the person
  perform public.agent_lead_close(l3, 'other', '');
  perform public.agent_lead_touch(l1, '{"channel":"call","summary":"Left a message"}');
  if jsonb_array_length(public.agent_lead_get(l2)->'touches') <> 1 or jsonb_array_length(public.agent_person_get(mary)->'touches') <> 1 then out := out || 'A TOUCH DOES NOT SHOW ON EVERY GOAL; '; end if;

  -- 2. working together; connecting a person who is not connect first leaves the goal unconnected (F5)
  ned := (public.agent_lead_people_add(l1, '{"name":"Ned Neighbour","phone":"021 555 0102","part":"neighbour"}')->>'contact_id')::uuid;
  dev := (public.agent_lead_people_add(l1, '{"name":"Dev Builder","part":"developer"}')->>'contact_id')::uuid;
  perform public.agent_person_connect(ned);
  if (select connected_at from public.leads where id = l1) is not null then out := out || 'CONNECTING NED MARKED THE SHARED GOAL CONNECTED; '; end if;
  perform public.agent_lead_touch(l1, jsonb_build_object('channel', 'door_knock', 'contact_id', ned));
  if jsonb_array_length(public.agent_lead_get(l2)->'touches') <> 1 then out := out || 'A TOUCH WITH NED SHOWS ON MARY''S OTHER GOAL; '; end if;
  perform public.agent_person_connect(mary);
  if (select relationship from public.crm_contacts where id = dev) <> 'lead' or (select connected_at from public.leads where id = l1) is null or (select connected_at from public.leads where id = l2) is null then out := out || 'CONNECT WRONG; '; end if;
  perform public.agent_lead_people_set(l1, dev, '{"connect_first":true}');
  if (select connected_at from public.leads where id = l1) is not null then out := out || 'A GOAL STAYS CONNECTED WITH A LEAD TO CONNECT FIRST; '; end if;
  perform public.agent_lead_people_set(l1, mary, '{"connect_first":true}');
  -- the old button and another owner the old way; the First visit files that owner by their record
  r := public.agent_lead_create('{"kind":"seller","address":"4 Together Lane, Kenmure, Dunedin","name":"Olive Owner"}'); l4 := (r->>'id')::uuid;
  otto := (public.agent_lead_person(l4, '{"as":"owner","name":"Otto Owner"}')->>'contact_id')::uuid;
  perform public.agent_lead_connect(l4);
  if (select relationship from public.crm_contacts where id = otto) <> 'lead' then out := out || 'AGENT_LEAD_CONNECT CONNECTS THE OTHER OWNER; '; end if;
  select property_id into pid from public.leads where id = l4; v := gen_random_uuid();
  perform public.agent_fv_start(v, pid, null, 'address', null, now());
  n := (select count(*) from public.crm_contacts);
  perform public.agent_fv_person(v, gen_random_uuid(), 'Otto Owner', '', '', true, null, true);
  if (select count(*) from public.crm_contacts) <> n or not exists (select 1 from public.property_people where property_id = pid and contact_id = otto) then out := out || 'THE FIRST VISIT MADE A SECOND RECORD FOR ANOTHER OWNER; '; end if;

  -- 3. "Same person?" (F2): same name whatever the details; a shared value with a different name; on the main path too
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Dora Double', 'other', 'unknown') returning id into old;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values (old, 'email', 'dora.double@example.com', true, 'tim');
  r := public.agent_lead_create('{"kind":"seller","place":"Behind Ross Creek","name":"Dora Double","phone":"021 555 0199"}'); dup := (r->'person'->>'contact_id')::uuid;
  if dup = old or (r->'person'->>'doubt_contact')::uuid is distinct from old or (r->'person'->>'doubt') not like 'Same name as Dora Double%' then out := out || 'NO NAME DOUBT: ' || r::text || '; '; end if;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Robert Brown', 'other', 'unknown') returning id into v;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values (v, 'mobile', '021 555 0300', true, 'tim');
  r2 := public.agent_lead_create('{"kind":"buyer","place":"Opoho","name":"Bob Brown","phone":"0215550300"}');
  if (r2->'person'->>'doubt') not like 'Same number as Robert Brown%' then out := out || 'NO NUMBER DOUBT: ' || r2::text || '; '; end if;
  r2 := public.agent_lead_person((public.agent_lead_create('{"kind":"buyer","place":"Waikouaiti"}')->>'id')::uuid, '{"as":"main","name":"Ned Neighbour"}');
  if r2->>'doubt' is null then out := out || 'NO DOUBT ON THE MAIN PATH; '; end if;
  -- "Same person" carries everything typed on the duplicate (F1): partners, wants, notes, tags
  perform public.agent_lead_person((r->>'id')::uuid, '{"as":"partner","name":"Pat Partner"}');
  perform public.agent_contact_save(dup, '{"notes":"Met at the school gate","want":{"type":"seller","motivation":"Moving north"}}');
  insert into public.crm_tags (name) values ('Practice tag') returning id into tg; insert into public.crm_contact_tags (contact_id, tag_id) values (dup, tg);
  perform public.agent_lead_step((r->>'id')::uuid, '{"title":"Call Dora","due_on":"2026-12-10"}');
  perform public.agent_lead_touch((r->>'id')::uuid, '{"channel":"call"}');
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'id')::uuid;
  perform public.agent_person_link_resolve(lk, true);
  if (select contact_id from public.leads where id = (r->>'id')::uuid) <> old or exists (select 1 from public.crm_tasks where contact_id = dup) or exists (select 1 from public.crm_communication_links where contact_id = dup)
     or (select archived_at from public.crm_contacts where id = dup) is null then out := out || 'SAME PERSON LEFT THE GOAL, STEP OR TOUCH; '; end if;
  if not exists (select 1 from public.crm_relationships where from_contact_id = old and relationship = 'partner') or (select motivation from public.crm_profiles where contact_id = old and lead_id is null and profile_type = 'seller') <> 'Moving north'
     or (select notes from public.crm_contacts where id = old) not like '%Met at the school gate%' or not exists (select 1 from public.crm_contact_tags where contact_id = old and tag_id = tg)
     or (public.agent_person_get(dup)->'joined_to'->>'id')::uuid is distinct from old then out := out || 'SAME PERSON LOST SOMETHING TYPED: ' || coalesce((select notes from public.crm_contacts where id = old), '') || '; '; end if;
  out := out || 'same person: partner, want, notes, tag carried; ';
  -- (R1) never refused: both hold a seller want of their own and the goal has its own too: joined, and the duplicate's want is written
  -- into the kept person's notes in plain words; (R5) a relationship between the two stays on the archived record
  r := public.agent_lead_create('{"kind":"seller","place":"Pine Hill","name":"Dora Double","phone":"021 555 0298"}'); dup := (r->'person'->>'contact_id')::uuid;
  perform public.agent_contact_save(dup, '{"want":{"type":"seller","motivation":"Other plans","price_expectation":"640000"}}'); perform public.agent_lead_want((r->>'id')::uuid, '{"motivation":"Goal plan"}');
  insert into public.crm_relationships (from_contact_id, to_contact_id, relationship) values (dup, old, 'family');
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'id')::uuid;
  begin perform public.agent_person_link_resolve(lk, true); exception when others then out := out || 'SAME PERSON REFUSED: ' || sqlerrm || '; '; end;
  if (select archived_at from public.crm_contacts where id = dup) is null or (select notes from public.crm_contacts where id = old) not like '%From the record joined on %, what they want as a seller: motivation Other plans; price hopes $640,000.%'
     or (select notes from public.crm_contacts where id = old) like '%Dora Double%' or (select motivation from public.crm_profiles where lead_id = (r->>'id')::uuid) <> 'Goal plan' then out := out || 'R1 WANT NOT WRITTEN OUT: ' || coalesce((select notes from public.crm_contacts where id = old), '') || '; '; end if;
  if exists (select 1 from jsonb_array_elements(public.agent_person_get(old)->'around') x where (x->>'other_id')::uuid in (dup, old)) then out := out || 'THE KEPT PERSON IS IN THEIR OWN PEOPLE AROUND THEM; '; end if;
  -- (R2) "Same person" onto a record already a contact: the goal is connected; (R4) the date is the day they became one
  update public.crm_contacts set relationship = 'contact', contact_since = '2026-10-01T00:00:00Z' where id = old;
  r := public.agent_lead_create('{"kind":"buyer","place":"Saint Clair","name":"Dora Double","phone":"021 555 0297"}');
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'id')::uuid;
  perform public.agent_person_link_resolve(lk, true);
  if (select connected_at from public.leads where id = (r->>'id')::uuid) is distinct from '2026-10-01T00:00:00Z'::timestamptz then out := out || 'R2 A GOAL JOINED ONTO A CONTACT IS NOT CONNECTED; '; end if;
  v := (public.agent_lead_create(jsonb_build_object('kind', 'seller', 'contact_id', old))->>'id')::uuid;
  if (select connected_at from public.leads where id = v) is null then out := out || 'R2 ADD A GOAL FOR A CONTACT IS NOT CONNECTED; '; end if;
  v := (public.agent_lead_create('{"kind":"buyer","place":"Corstorphine"}')->>'id')::uuid; perform public.agent_lead_person(v, jsonb_build_object('as', 'main', 'contact_id', old));
  if (select connected_at from public.leads where id = v) is null then out := out || 'R2 THE MAIN PATH TO A CONTACT IS NOT CONNECTED; '; end if;
  perform public.agent_lead_people_add(v, '{"name":"Lia Lead","part":"co_buyer"}');
  perform public.agent_lead_people_set(v, (select contact_id from public.lead_people where lead_id = v and not connect_first), '{"connect_first":true}');
  if (select connected_at from public.leads where id = v) is not null then out := out || 'R4 CONNECT FIRST TO A LEAD LEFT IT CONNECTED; '; end if;
  perform public.agent_lead_people_set(v, old, '{"connect_first":true}');
  if (select connected_at from public.leads where id = v) is distinct from '2026-10-01T00:00:00Z'::timestamptz then out := out || 'R4 THE DATE WAS LOST; '; end if;
  out := out || 'R1 joined and written out, R2 three routes connected, R4 date kept; ';
  -- (T1) a goal reopened after its person connected through another goal is connected
  r := public.agent_lead_create('{"kind":"seller","place":"Kew","name":"Tia Twogoals"}'); v := (r->'person'->>'contact_id')::uuid;
  r2 := public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'place', 'Kew', 'contact_id', v));
  perform public.agent_lead_close((r->>'id')::uuid, 'other', ''); perform public.agent_person_connect(v); perform public.agent_lead_reopen((r->>'id')::uuid);
  if (select connected_at from public.leads where id = (r->>'id')::uuid) is null then out := out || 'T1 A REOPENED GOAL IS NOT CONNECTED; '; end if;
  -- (T2) two long notes joined: the kept notes can be saved again unchanged or shorter, never longer
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, notes) values ('person', 'Lena Longnotes', 'other', 'unknown', repeat('a', 15000)) returning id into old;
  r := public.agent_lead_create('{"kind":"buyer","place":"Roslyn","name":"Lena Longnotes"}'); dup := (r->'person'->>'contact_id')::uuid;
  perform public.agent_contact_save(dup, jsonb_build_object('notes', repeat('b', 15000)));
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'id')::uuid; perform public.agent_person_link_resolve(lk, true);
  n := length((select notes from public.crm_contacts where id = old));
  begin perform public.agent_contact_save(old, jsonb_build_object('notes', (select notes from public.crm_contacts where id = old))); exception when others then out := out || 'T2 UNCHANGED LONG NOTES REFUSED: ' || sqlerrm || '; '; end;
  begin perform public.agent_contact_save(old, jsonb_build_object('notes', left((select notes from public.crm_contacts where id = old), n - 100))); exception when others then out := out || 'T2 SHORTER LONG NOTES REFUSED; '; end;
  begin perform public.agent_contact_save(old, jsonb_build_object('notes', (select notes from public.crm_contacts where id = old) || ' more')); out := out || 'T2 NOTES GREW PAST THE LIMIT; '; exception when others then if sqlerrm not like 'That is too long%' then out := out || 'T2: ' || sqlerrm || '; '; end if; end;
  if (select notes from public.crm_contacts where id = old) not like '%From the record joined on %, their notes: bbb%' then out := out || 'T2 JOINED NOTES LINE WRONG; '; end if;
  out := out || 'T1 reopened goal connected, T2 long notes saved (' || n || ' characters); ';
  -- F3: a duplicate co-owner who has another goal: their owner link at the place ends, the First visit lists each person once
  r := public.agent_lead_create('{"kind":"seller","address":"9 Twice Road, Kenmure, Dunedin","name":"Cara Coowner"}');
  r2 := public.agent_lead_people_add((r->>'id')::uuid, '{"name":"Ned Neighbour","part":"co_owner"}'); dup := (r2->>'contact_id')::uuid;
  perform public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'place', 'Mosgiel', 'contact_id', dup));
  select x.id into lk from public.person_links x join public.lead_people y on y.id = x.source_id where x.source = 'lead_person' and y.lead_id = (r->>'id')::uuid and y.contact_id = dup;
  perform public.agent_person_link_resolve(lk, true);
  select property_id into pid from public.leads where id = (r->>'id')::uuid;
  if exists (select 1 from public.crm_property_links where contact_id = dup and property_id = pid and is_current) or (select archived_at from public.crm_contacts where id = dup) is not null
     or (select count(*) from jsonb_array_elements(public.agent_lead_people_for(pid)) x where x->>'name' = 'Ned Neighbour') <> 1 then out := out || 'THE DUPLICATE CO-OWNER IS STILL ON THE PLACE; '; end if;

  -- 4. "Use that record"
  perform public.agent_contact_owns(ned, '{"address":"30 Record Street, Mosgiel, Dunedin"}');
  l3 := (public.agent_lead_create(jsonb_build_object('kind', 'seller', 'contact_id', mary))->>'id')::uuid;
  begin perform public.agent_lead_save(l3, '{"address":"30 Record St, Mosgiel, Dunedin"}'); out := out || 'NOT OFFERED; ';
  exception when others then if sqlerrm not like '%Use that record%' then out := out || 'USE RECORD: ' || sqlerrm || '; '; end if; end;
  select id into pid from public.properties where address = '30 Record Street, Mosgiel, Dunedin';
  perform public.agent_lead_use_record(l3, pid, '30 Record St, Mosgiel, Dunedin');
  if (select property_id from public.leads where id = l3) <> pid then out := out || 'USE THAT RECORD DID NOT MOVE THE LEAD; '; end if;
  begin perform public.agent_lead_use_record(l1, (select property_id from public.leads where id = l4), '4 Together Lane, Kenmure, Dunedin'); out := out || 'MOVED ONTO A FILE; '; exception when others then null; end;

  -- 5. archive and bring back, and the edges (F6)
  begin perform public.agent_person_archive(mary); out := out || 'ARCHIVED WITH AN OPEN GOAL; '; exception when others then null; end;
  r := public.agent_lead_create('{"kind":"buyer","place":"Liberton","name":"Gina Gone"}'); v := (r->'person'->>'contact_id')::uuid;
  perform public.agent_lead_person(l2, jsonb_build_object('as', 'told_by', 'contact_id', v));
  perform public.agent_lead_close((r->>'id')::uuid, 'no_reply', '');
  begin perform public.agent_person_archive(v); out := out || 'ARCHIVED WHO TOLD YOU ABOUT AN OPEN LEAD; '; exception when others then null; end;
  update public.leads set told_by_contact_id = null where id = l2;
  perform public.agent_person_archive(v);
  begin perform public.agent_lead_reopen((r->>'id')::uuid); out := out || 'REOPENED WITH AN ARCHIVED PERSON; '; exception when others then if sqlerrm <> 'Bring Gina Gone back from Archived first' then out := out || 'REOPEN: ' || sqlerrm || '; '; end if; end;
  perform public.agent_person_restore(v); perform public.agent_lead_reopen((r->>'id')::uuid);
  begin perform public.agent_person_restore(old); out := out || 'NOT ARCHIVED BROUGHT BACK; '; exception when others then null; end;

  -- 6. what the live page reads is still there (fields only added)
  r := public.agent_leads()->0; r2 := public.agent_lead_get(l1);
  if not (r ?& array['id', 'kind', 'status', 'place', 'property_id', 'address', 'profile_only', 'contact_id', 'name', 'connected_at', 'lockedon_added_at', 'became_file_at', 'closed_at', 'closed_reason', 'created_at', 'updated_at', 'step', 'people', 'doubts'])
     or not (r2 ?& array['property', 'person', 'told_by_person', 'owners', 'around', 'touches', 'steps', 'place_notes', 'note_key', 'people', 'doubts', 'want'])
     or not (public.agent_person_get(mary) ?& array['id', 'name', 'methods', 'archived', 'around', 'owns', 'wants', 'touches', 'leads', 'goals']) then out := out || 'A FIELD THE LIVE PAGE READS IS GONE; '; end if;

  select count(*), md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig1, sigsha1 from public.signatures;
  select md5(pg_get_functiondef('public.guard_signed_agreement()'::regprocedure)) into g1;
  -- the doubts that were there before, not on leads, are exactly as they were
  if (select md5(coalesce(string_agg(id::text || coalesce(doubt, '') || coalesce(doubt_contact_id::text, ''), ',' order by id), '')) from public.person_links
       where doubt is not null and source not in ('lead', 'lead_person') and created_at < now()) is distinct from dbt0 then out := out || 'A DOUBT NOT ON A LEAD CHANGED (END); '; end if;
  out := out || 'doubts not on leads untouched; guard ' || g1 || '; ';
  if sig1 <> sig0 or sigsha1 <> sigsha or g1 <> g0 then out := out || 'A SIGNED RECORD OR GUARD CHANGED; '; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
