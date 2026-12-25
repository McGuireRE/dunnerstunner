set local statement_timeout = '20s';
-- Rollback test for migration 097 (the check for doubles). Built by tests/data-care-2-rollback.js 097, which puts the whole migration inside
-- the block, so one statement applies it, runs the checks and then raises, which undoes it all. Needs 096 first. The output is one line:
-- "all N checks passed" or "PROBLEMS: ...". Invented data only: streets "Rbdb ...", emails at example.com, numbers 021 000 0xxx. Of the rows
-- already there it only counts and compares; it prints none of them. Nothing is emailed or texted.
do $t$
declare n int := 0; bad text := ''; x text; j jsonb; j2 jsonb; k int; r record; u uuid; it text; seen text;
  agent text := '{"sub":"00000000-0000-4000-8000-0000000000e3","email":"rb-db-agent@example.com","role":"authenticated"}';
  other text := '{"sub":"00000000-0000-4000-8000-0000000000e4","email":"rb-db-owner@example.com","role":"authenticated"}';
  guards text; sealed0 text; events0 text; mail0 bigint; h1 uuid; h2 uuid; h3 uuid; h4 uuid; h5 uuid; f1 uuid; f2 uuid; ka uuid; go uuid; c3 uuid; c4 uuid; fr uuid; g1 uuid; g2 uuid; g3 uuid; g4 uuid;
  m1 uuid; m2 uuid; m3 uuid; d1 uuid; d2 uuid; v1 uuid := gen_random_uuid(); v2 uuid := gen_random_uuid(); tg uuid; ag uuid; pp uuid; pp2 uuid; pp3 uuid; su uuid; tl uuid; ap uuid; lk uuid;
begin
  perform set_config('lock_timeout', '5s', true);
  insert into public.agents (email, name) values ('rb-db-agent@example.com', 'RB Agent') on conflict do nothing;
  perform set_config('request.jwt.claims', agent, true);
  select md5(string_agg(pg_get_triggerdef(t.oid), '|' order by c.relname, t.tgname)) into guards from pg_trigger t join pg_class c on c.oid = t.tgrelid where c.relnamespace = 'public'::regnamespace and not t.tgisinternal;
  -- everything signed, sent or sealed that is already there: compared again at the very end
  select md5(concat_ws('|', (select string_agg(md5(t::text), '' order by t.id) from public.agreements t where t.status <> 'draft'), (select string_agg(md5(t::text), '' order by t.id) from public.signatures t),
    (select string_agg(md5(t::text), '' order by t.id) from public.appraisal_snapshots t), (select string_agg(md5(t::text), '' order by t.id) from public.aml_files t), (select string_agg(md5(t::text), '' order by t.id) from public.property_forms t))) into sealed0;
  select count(*) into mail0 from public.email_log;

-- 097: the check for doubles (DATA-CARE-PLAN.md, Part 4; Tim said yes to the drawing, pictures 4 to 7). A holding number. Needs 096 and 083.
--
-- Tim's words: "a check for duplicate people, properties and goals, with a list for me to approve before anything is merged." Nothing here
-- joins by itself, and neither side is chosen for him.
--
-- 1. doubles_told_apart: the one new table: pairs he has said are "Not the same" (smaller id first, who, when). Nothing held before does
--    this: property_events' filed_as_different is only written while a new file is being made, and person_links forgets the other person once
--    he answers. Read by an agent only, written by agent_double_tell only.
-- 2. doubles_pairs(): the possible doubles now. People: two live people with the same phone number or email, or the same full name at the same
--    home. Homes: two files whose addresses are the same by the portal's own address match (034) or key (054). Goals: two open goals of one
--    kind, for the same person, at the same home. Never one in Removed, archived, closed or told apart.
-- 3. double_known(kind): EVERY foreign key to crm_contacts (25), properties (51) and leads (7), and the columns that point at one without a
--    key, each with what a join does: 'moves', 'stays' (with why) or 'stops' (a reason to refuse). It is data, so the join, the lock, the mark
--    and the test all read the one list. double_strangers looks in the catalogue as he taps for any other key or id column holding the record
--    that would go: the join is then refused in plain words and nothing is moved by guess. A JOB THAT ADDS A KEY TO ONE OF THE THREE ADDS ITS
--    LINE HERE.
-- 4. agent_doubles, agent_double_get: the list, and two side by side with what would move and stay either way, and seen: a mark of every row
--    either record is named on. agent_double_tell: "Not the same", and its undo.
-- 5. agent_person_double_join, agent_home_double_join, agent_goal_double_join: each one transaction, one pair. If anything on either record
--    changed since he looked, nothing is joined and the pair comes back. They lock without waiting and try again (061, 068, 069), so two taps in
--    opposite orders never wait on each other. They send nothing and sign nobody up. What moved, with its ids, is kept on the one that went.
-- 6. Reused, not copied: agent_person_link_resolve (061) and lead_person_join (063) for a person's links and goals; lead_stamp_connected (061);
--    agent_property_shelve (096) for the home that goes. lead_person_join is replaced (last file 063, the same as live) only to give its last
--    part a name, person_join_rest, word for word: a person with no goal needs it too.
--    A no to emails follows one rule, 083's person_carry_no, called here too for a person no question links.
-- 7. Replaced from 063 (the same as live): guard_property_document lets a file Tim added move to the home kept, only while a join does it; a
--    signed document still never changes, and no path, fingerprint, size or date does. log_property_document writes that move in its history.
--    Replaced from 096: agent_property_shelve refuses to bring a joined file back. Replaced from 061: agent_lead_reopen refuses a joined goal.
-- 8. leads.joined (one new column) and one more closed_reason, 'joined'.
-- Additive: nothing is dropped but the check on closed_reason, put straight back with the one more word. No signed, sent or sealed record,
-- signature or fingerprint changes, and nothing on LockedOn is touched.

do $$ begin
  if to_regclass('public.buyer_plans') is null or to_regclass('public.area_reports') is null or to_regclass('public.named_shares') is null then
    raise exception 'Buyer development (085), area reports (086) and appraisal sharing (092) go live before this one'; end if;
  if to_regprocedure('public.person_carry_no(uuid,uuid)') is null then raise exception 'The "Same person" fix (083) goes live before this one'; end if;
end $$;

create table if not exists public.doubles_told_apart (   -- there already only when 097 was undone after it had been used
  kind text not null check (kind in ('person', 'home', 'goal')),
  a uuid not null,
  b uuid not null,
  told_at timestamptz not null default now(),
  told_by text not null default '' check (length(told_by) <= 254),
  primary key (kind, a, b),
  check (a < b)
);
comment on table public.doubles_told_apart is 'Two people, homes or goals Tim has said are not the same (097), so the check for doubles never shows them again. Ids only.';
alter table public.doubles_told_apart enable row level security;
drop policy if exists doubles_told_apart_agent_read on public.doubles_told_apart;
create policy doubles_told_apart_agent_read on public.doubles_told_apart for select to authenticated using (public.is_agent());
revoke all on public.doubles_told_apart from public, anon, authenticated;
grant select on public.doubles_told_apart to authenticated;

alter table public.leads add column if not exists joined jsonb check (joined is null or jsonb_typeof(joined) = 'object');
comment on column public.leads.joined is 'Set on a goal closed by a join (097): the goal kept, when, who, and what moved to it. Empty on every other goal.';
alter table public.leads drop constraint leads_closed_reason_check;
alter table public.leads add constraint leads_closed_reason_check check (closed_reason = any (array['sold_other', 'not_selling', 'no_reply', 'other', 'joined']));   -- 097: joined

-- ───── what a join does with every pointer ─────
create function public.double_known(p_kind text) returns table (col text, does text, note text)
language sql immutable set search_path = public as $$
  select x.col, x.does, x.note from (values
    -- people: every foreign key to crm_contacts
    ('person', 'agreement_people.contact_id', 'moves', 'only on a draft nobody has signed; a sent or signed one makes that person the one to keep'),
    ('person', 'aml_files.contact_id', 'stops', 'an ID check'),
    ('person', 'area_reports.contact_id', 'moves', 'area reports made for them; a copy already sent never changes'),
    ('person', 'appraisal_priorities.contact_id', 'stops', 'answers given while signed in'),
    ('person', 'crm_communication_links.contact_id', 'moves', 'calls and visits; one already on the person kept is not repeated'),
    ('person', 'crm_contact_changes.contact_id', 'stays', 'the change history of the record that went, and it never changes'),
    ('person', 'crm_contact_methods.contact_id', 'stays', 'numbers and emails are copied to the person kept, with any opt-out; the record that went keeps its own'),
    ('person', 'crm_contact_tags.contact_id', 'stays', 'tags are copied to the person kept'),
    ('person', 'crm_profiles.contact_id', 'moves', 'what they want; where the person kept already has one, it goes into the notes'),
    ('person', 'crm_property_links.contact_id', 'stays', 'places are copied to the person kept, and end on the record that went'),
    ('person', 'crm_relationships.from_contact_id', 'moves', 'the people around them; never one already there'),
    ('person', 'crm_relationships.to_contact_id', 'moves', 'the people around them; never one already there'),
    ('person', 'crm_tasks.contact_id', 'moves', 'next steps'),
    ('person', 'first_visit_people.contact_id', 'moves', 'who was at a First visit'),
    ('person', 'lead_people.contact_id', 'moves', 'their goals; on a goal with both, the two rows become one'),
    ('person', 'leads.contact_id', 'moves', 'their goals'),
    ('person', 'leads.told_by_contact_id', 'moves', 'who told Tim'),
    ('person', 'person_links.contact_id', 'moves', 'which row in the portal is them'),
    ('person', 'person_links.doubt_contact_id', 'moves', 'a "Same person?" waiting on them'),
    ('person', 'property_document_events.contact_id', 'stays', 'history, and it never changes'),
    ('person', 'property_documents.contact_id', 'moves', 'their photos and documents; where each file is kept never changes'),
    ('person', 'property_people.contact_id', 'moves', 'the people on a property file; the name and email on the file stay as typed'),
    ('person', 'qa_answers.contact_id', 'moves', 'their answers to the portal''s questions'),
    ('person', 'ql_listings.vendor_contact_id', 'moves', 'a Quiet List home they are selling'),
    ('person', 'report_signups.contact_id', 'moves', 'the sales report and sale texts sign-up; the sign-up itself is not touched, so nobody is texted twice'),
    -- homes: every foreign key to properties
    ('home', 'agreements.property_id', 'stays', 'a draft never moves: its address, facts and people would go onto the home kept at its next save. So the home with one is kept, unless both have one'),
    ('home', 'appraisal_doc_opens.property_id', 'stops', 'a sent appraisal that was opened'),
    ('home', 'appraisal_events.property_id', 'stops', 'a sent appraisal'),
    ('home', 'appraisal_priorities.property_id', 'stops', 'answers given while signed in'),
    ('home', 'appraisal_snapshots.property_id', 'stops', 'a sent appraisal'),
    ('home', 'appraisal_vendor_plans.property_id', 'stops', 'what the owner planned on a sent appraisal'),
    ('home', 'appraisal_views.property_id', 'moves', 'draft appraisals; a sent one stops the join'),
    ('home', 'appraisal_withdrawals.property_id', 'stops', 'a sent appraisal'),
    ('home', 'area_reports.property_id', 'moves', 'area reports made for that home; a copy already sent never changes'),
    ('home', 'buyer_feedback.property_id', 'stops', 'marketing has started'),
    ('home', 'buyer_plans.property_id', 'stays', 'a home holds one buyer plan: the home with one is kept, unless both have one'),
    ('home', 'buyer_profiles.property_id', 'stays', 'with the buyer plan'),
    ('home', 'campaign_stats.property_id', 'stops', 'marketing has started'),
    ('home', 'council_lookups.property_id', 'stays', 'a public record looked up for that file; it can be looked up again'),
    ('home', 'council_use_log.property_id', 'stays', 'a history of lookups, and it never changes'),
    ('home', 'crm_communication_links.property_id', 'moves', 'calls and visits; one already on the home kept is not repeated'),
    ('home', 'crm_profiles.property_id', 'moves', 'what a person wants for that home'),
    ('home', 'crm_property_links.property_id', 'stays', 'who owns it is copied to the home kept, and ends on the file that went'),
    ('home', 'crm_tasks.property_id', 'moves', 'next steps'),
    ('home', 'first_visits.property_id', 'stays', 'a First visit writes its facts onto its own file at each save, so it never moves: the home with one is kept, unless both have one'),
    ('home', 'leads.property_id', 'moves', 'goals'),
    ('home', 'named_shares.property_id', 'stops', 'a sent appraisal that was shared'),
    ('home', 'offer_agreements.property_id', 'stops', 'an offer'),
    ('home', 'offer_blanks.property_id', 'stops', 'an offer form'),
    ('home', 'offer_confirm_holds.property_id', 'stops', 'an offer'),
    ('home', 'offer_deposit_holders.property_id', 'stops', 'an offer'),
    ('home', 'offer_documents.property_id', 'stops', 'an offer'),
    ('home', 'offer_drafts.property_id', 'stops', 'an offer'),
    ('home', 'offer_events.property_id', 'stops', 'an offer'),
    ('home', 'offer_holds.property_id', 'stops', 'an offer'),
    ('home', 'offer_links.property_id', 'stops', 'an offer'),
    ('home', 'offer_mail_drafts.property_id', 'stops', 'an offer'),
    ('home', 'offer_mail_log.property_id', 'stops', 'an offer'),
    ('home', 'offer_requests.property_id', 'stops', 'an offer'),
    ('home', 'offer_rounds.property_id', 'stops', 'an offer'),
    ('home', 'offer_signings.property_id', 'stops', 'an offer'),
    ('home', 'person_links.property_id', 'moves', 'with the row each one is about'),
    ('home', 'prelistings.property_id', 'moves', 'an appointment, only when the home kept has none; one that was sent stops the join'),
    ('home', 'property_document_events.property_id', 'stays', 'history, and it never changes'),
    ('home', 'property_documents.property_id', 'moves', 'photos and documents Tim filed; where each file is kept never changes'),
    ('home', 'property_events.property_id', 'stays', 'history, and it never changes'),
    ('home', 'property_fact_values.property_id', 'stays', 'what each source said about the home, and it never changes'),
    ('home', 'property_forms.property_id', 'stops', 'a document after signing'),
    ('home', 'property_inspections.property_id', 'stays', 'as a First visit; one that was sent stops the join'),
    ('home', 'property_offers.property_id', 'stops', 'an offer'),
    ('home', 'property_people.property_id', 'moves', 'people on the file; one already on the home kept, or taken off a file, stays'),
    ('home', 'property_profile.property_id', 'stays', 'the facts chosen for that file; the home kept keeps its own'),
    ('home', 'property_rooms.property_id', 'stays', 'with the First visit'),
    ('home', 'property_timelines.property_id', 'stays', 'a home holds one timeline, and the home kept has its own'),
    ('home', 'qa_answers.property_id', 'moves', 'answers Tim filled in, where the home kept has none to that question'),
    ('home', 'ql_listings.property_id', 'stops', 'marketing has started'),
    -- goals: every foreign key to leads
    ('goal', 'area_reports.lead_id', 'moves', 'area reports made for it; a copy already sent never changes'),
    ('goal', 'crm_communication_links.lead_id', 'moves', 'calls and visits'),
    ('goal', 'crm_profiles.lead_id', 'moves', 'what they want; where the goal kept already has it, it goes into the notes'),
    ('goal', 'crm_tasks.lead_id', 'moves', 'steps; a goal has one open step, so where both do, the second goes into the notes'),
    ('goal', 'lead_people.lead_id', 'moves', 'people not already on the goal kept'),
    ('goal', 'property_notes.lead_id', 'moves', 'notes about the home'),
    ('goal', 'report_signups.lead_id', 'moves', 'the sign-up the goal came from; nothing is sent'),
    -- columns that point at one of the three without a key
    ('home', 'record_shelf.record_id', 'stays', 'the shelf itself: the file that goes is put on it'),
    ('home', 'qa_answers.source_ref', 'moves', 'who they had in mind for the home, kept under the home itself; it goes with its answer'),
    ('home', 'offer_hits.property_id', 'stops', 'an offer form that was opened'),
    ('goal', 'person_links.source_id', 'stays', 'the row that says whose goal it was; the closed goal keeps its person'),
    ('person', 'doubles_told_apart.a', 'stays', 'a pair already told apart'), ('person', 'doubles_told_apart.b', 'stays', 'a pair already told apart'),
    ('home', 'doubles_told_apart.a', 'stays', 'a pair already told apart'), ('home', 'doubles_told_apart.b', 'stays', 'a pair already told apart'),
    ('goal', 'doubles_told_apart.a', 'stays', 'a pair already told apart'), ('goal', 'doubles_told_apart.b', 'stays', 'a pair already told apart')
  ) x(kind, col, does, note) where x.kind = p_kind
$$;
revoke all on function public.double_known(text) from public, anon, authenticated;

create function public.double_table(p_kind text) returns regclass language sql immutable set search_path = public as $$
  select case p_kind when 'person' then 'public.crm_contacts'::regclass when 'home' then 'public.properties'::regclass when 'goal' then 'public.leads'::regclass end
$$;
revoke all on function public.double_table(text) from public, anon, authenticated;

-- the pointers not on that list that hold this record now: '' when there are none
create function public.double_strangers(p_kind text, p_id uuid) returns text
language plpgsql stable security definer set search_path = public as $$
declare r record; hit boolean; o text := '';
begin
  for r in
    select c.relname as t, a.attname as f, a.atttypid = 'uuid[]'::regtype as many
      from pg_attribute a join pg_class c on c.oid = a.attrelid
     where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and a.attnum > 0 and not a.attisdropped
       and (exists (select 1 from pg_constraint k where k.contype = 'f' and k.conrelid = c.oid and k.confrelid = public.double_table(p_kind) and a.attnum = any (k.conkey))
            or (a.attname <> 'id' and a.atttypid in ('uuid'::regtype, 'uuid[]'::regtype) and not exists (select 1 from pg_constraint k where k.contype = 'f' and k.conrelid = c.oid and a.attnum = any (k.conkey))))
       and not exists (select 1 from public.double_known(p_kind) n where n.col = c.relname || '.' || a.attname)
       and not (c.relname = 'properties' and a.attname = 'replaced_by')   -- the Diary's pointer (its own migration): a home that went before points here, and the join points it at the home kept
     order by 1, 2
  loop
    execute format(case when r.many then 'select exists (select 1 from public.%I where $1 = any (%I))' else 'select exists (select 1 from public.%I where %I = $1)' end, r.t, r.f) into hit using p_id;
    if hit then o := o || case when o = '' then '' else ', ' end || replace(r.t, '_', ' '); end if;
  end loop;
  return o;
end $$;
revoke all on function public.double_strangers(text, uuid) from public, anon, authenticated;

-- a mark of the record and every row it is named on, so a change between looking and tapping is seen
create function public.double_mark(p_kind text, p_id uuid) returns text
language plpgsql stable security definer set search_path = public as $$
declare r record; h text; o text;
begin
  execute format('select md5(t::text) from %s t where t.id = $1', public.double_table(p_kind)) into o using p_id;
  for r in select split_part(n.col, '.', 1) t, split_part(n.col, '.', 2) f, n.col from public.double_known(p_kind) n where n.col not like 'doubles_told_apart.%' order by n.col loop
    execute format('select md5(string_agg(md5(t::text), '','' order by md5(t::text))) from public.%I t where t.%I = $1', r.t, r.f) into h using p_id;
    o := o || coalesce(r.col || h, '');
  end loop;
  return md5(o);
end $$;
revoke all on function public.double_mark(text, uuid) from public, anon, authenticated;

-- the rows a join may move, kept on the record that went: {table.column: [ids]}
create function public.double_moving(p_kind text, p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r record; h jsonb; o jsonb := '{}'::jsonb;
begin
  for r in select split_part(n.col, '.', 1) t, split_part(n.col, '.', 2) f, n.col from public.double_known(p_kind) n where n.does = 'moves' order by n.col loop
    execute format('select jsonb_agg(t.id order by t.id) from public.%I t where t.%I = $1', r.t, r.f) into h using p_id;
    if h is not null then o := o || jsonb_build_object(r.col, h); end if;
  end loop;
  return o;
end $$;
revoke all on function public.double_moving(text, uuid) from public, anon, authenticated;

create function public.double_n(n bigint, one text, many text) returns text language sql immutable set search_path = public as $$
  select n || ' ' || case when n = 1 then one else many end
$$;
revoke all on function public.double_n(bigint, text, text) from public, anon, authenticated;

create function public.person_shown(p_contact uuid) returns text language sql stable security definer set search_path = public as $$
  select coalesce((select coalesce(nullif(btrim(c.display_name), ''), nullif(btrim(c.legal_name), ''), nullif(btrim(c.preferred_name), ''), nullif(btrim(concat_ws(' ', c.first_name, c.last_name)), '')) from public.crm_contacts c where c.id = p_contact), 'Name not known')
$$;
revoke all on function public.person_shown(uuid) from public, anon, authenticated;

-- ───── the possible doubles, now ─────
create function public.doubles_pairs() returns table (kind text, a uuid, b uuid, why text)
language sql stable security definer set search_path = public as $$
  with live as (
    select c.id, public.norm_name(coalesce(nullif(btrim(c.display_name), ''), c.legal_name, c.preferred_name)) nm, public.norm_name(c.legal_name) lg
      from public.crm_contacts c where c.kind = 'person' and c.archived_at is null),
  meth as (
    select distinct m.contact_id, case when m.kind = 'email' then 'email' else 'phone number' end k, m.value_norm v
      from public.crm_contact_methods m join live on live.id = m.contact_id where m.kind in ('email', 'mobile', 'phone') and coalesce(m.value_norm, '') <> ''),
  nms as (select id, nm from live where nm like '% %' union select id, lg from live where lg like '% %'),
  at as (
    select l.contact_id, l.property_id from public.crm_property_links l where l.is_current
    union select l.contact_id, l.property_id from public.person_links l where l.property_id is not null
    union select p.contact_id, l.property_id from public.lead_people p join public.leads l on l.id = p.lead_id where l.property_id is not null
    union select l.contact_id, l.property_id from public.leads l where l.property_id is not null and l.contact_id is not null),
  ppl as (
    select x.contact_id a, y.contact_id b, x.k from meth x join meth y on y.k = x.k and y.v = x.v and x.contact_id < y.contact_id
    union
    select x.id, y.id, 'name' from nms x join nms y on y.nm = x.nm and x.id < y.id
     where exists (select 1 from at p join at q on q.property_id = p.property_id where p.contact_id = x.id and q.contact_id = y.id)),
  homes as (
    select p.id, p.address, public.lead_addr(p.address) ad, public.appraisal_addr_parts(p.address)->>'num' num, public.sales_prop_key(p.address) k
      from public.properties p where btrim(coalesce(p.address, '')) <> '' and not public.property_is_removed(p.id)),
  hh as (
    select x.id a, y.id b, x.ad a1, y.ad b1, case when x.k = y.k then 'same' else public.appraisal_addr_match(x.address, y.address) end m
      from homes x join homes y on x.id < y.id and (x.num = y.num or x.k = y.k)),
  gg as (
    select x.id a, y.id b, x.kind k from public.leads x join public.leads y on x.id < y.id and y.kind = x.kind and y.contact_id = x.contact_id and y.status = 'open'
     where x.status = 'open' and x.property_id is not distinct from y.property_id
       and (x.kind = 'seller' or lower(public.lead_addr(x.place)) = lower(public.lead_addr(y.place)))),
  everyone as (
    select 'person' kind, p.a, p.b, case when bool_or(p.k = 'phone number') and bool_or(p.k = 'email') then 'Same phone number and email' when bool_or(p.k = 'phone number') then 'Same phone number'
        when bool_or(p.k = 'email') then 'Same email' else 'Same name, same home' end why from ppl p group by p.a, p.b
    union all
    select 'home', h.a, h.b, case when h.m = 'maybe' then 'Same street and number, one with no suburb' when lower(h.a1) = lower(h.b1) then 'Same address' else 'Same address, written two ways' end from hh h
     where h.m in ('same', 'maybe')
       and not exists (select 1 from public.property_events e, jsonb_array_elements(case when jsonb_typeof(e.detail->'like') = 'array' then e.detail->'like' else '[]'::jsonb end) k
                        where e.kind = 'filed_as_different' and ((e.property_id = h.a and k->>'id' = h.b::text) or (e.property_id = h.b and k->>'id' = h.a::text)))
    union all
    select 'goal', g.a, g.b, case when g.k = 'seller' then 'Same person, same home' else 'Same person, both looking to buy' end from gg g)
  select e.kind, e.a, e.b, e.why from everyone e where not exists (select 1 from public.doubles_told_apart t where t.kind = e.kind and t.a = e.a and t.b = e.b)
$$;
revoke all on function public.doubles_pairs() from public, anon, authenticated;

-- ───── what is formal about a person: '' or why they must be the one kept ─────
create function public.person_formal(p_contact uuid) returns text
language plpgsql stable security definer set search_path = public as $$
declare c public.crm_contacts;
begin
  select * into c from public.crm_contacts where id = p_contact;
  if exists (select 1 from public.property_people x where x.user_id is not null and (x.contact_id = p_contact or x.id in (select l.source_id from public.person_links l where l.contact_id = p_contact and l.source = 'property_people')))
     or exists (select 1 from public.prelistings x where x.user_id is not null and x.id in (select l.source_id from public.person_links l where l.contact_id = p_contact and l.source = 'prelisting'))
     or exists (select 1 from public.agreement_people x where x.user_id is not null and (x.contact_id = p_contact or x.id in (select l.source_id from public.person_links l where l.contact_id = p_contact and l.source = 'agreement_people')))
     or exists (select 1 from public.appraisal_priorities x where x.contact_id = p_contact) then return 'has a sign-in'; end if;
  if c.aml_status is distinct from 'none' or exists (select 1 from public.aml_files x where x.contact_id = p_contact) then return 'has had an ID check'; end if;
  if exists (select 1 from public.agreement_people x join public.agreements g on g.id = x.agreement_id
              where (x.contact_id = p_contact or x.id in (select l.source_id from public.person_links l where l.contact_id = p_contact and l.source = 'agreement_people'))
                and (x.signed_at is not null or x.id_verified_at is not null or g.status <> 'draft' or g.sent_at is not null or g.signed_at is not null or g.countersigned_at is not null)) then return 'is on an agreement that was sent or signed'; end if;
  if exists (select 1 from public.person_links l where l.contact_id = p_contact and l.source = 'offer_signer') then return 'is on an offer that was sent or signed'; end if;
  return '';
end $$;
revoke all on function public.person_formal(uuid) from public, anon, authenticated;

-- a name or fact on the record that goes that differs from the one kept: words for the notes, '' when nothing differs
create function public.person_join_words(p_go uuid, p_keep uuid) returns text
language plpgsql stable security definer set search_path = public as $$
declare g public.crm_contacts; k public.crm_contacts; o text; gj jsonb; kj jsonb; f text[];
begin
  select * into g from public.crm_contacts where id = p_go; select * into k from public.crm_contacts where id = p_keep;
  gj := to_jsonb(g); kj := to_jsonb(k);
  foreach f slice 1 in array array[array['display_name', 'saved as'], array['legal_name', 'legal name'], array['first_name', 'first name'], array['last_name', 'last name'], array['preferred_name', 'goes by'],
      array['salutation', 'greeting'], array['organisation_name', 'firm'], array['lead_source', 'came from'], array['summary', 'summary'], array['primary_agent_email', 'agent'], array['lockedon_client_id', 'LockedOn number']] loop
    if btrim(coalesce(gj->>f[1], '')) <> '' and btrim(coalesce(kj->>f[1], '')) <> '' and public.norm_name(gj->>f[1]) <> public.norm_name(kj->>f[1])
       -- a name already inside the one kept ("Sam" beside "Sam Sample") is no difference
       and not (f[1] in ('display_name', 'legal_name', 'first_name', 'last_name', 'preferred_name') and position(' ' || public.norm_name(gj->>f[1]) || ' ' in ' ' || public.norm_name(kj->>f[1]) || ' ') > 0)
       and not (f[1] = 'lead_source' and gj->>f[1] ~ '_') then o := concat_ws('; ', o, f[2] || ' ' || btrim(gj->>f[1])); end if;
  end loop;
  if g.temperature is distinct from k.temperature then o := concat_ws('; ', o, 'marked ' || lower(public.contact_temp_word(g.temperature))); end if;
  if g.how_met is not null and k.how_met is not null and (g.how_met, g.met_on, g.how_met_note) is distinct from (k.how_met, k.met_on, k.how_met_note) then
    o := concat_ws('; ', o, 'how you met ' || concat_ws(', ', lower(public.contact_how_word(g.how_met)), public.contact_day(g.met_on), nullif(btrim(g.how_met_note), ''))); end if;
  if g.marketing_consent = 'opted_in' and k.marketing_consent = 'unknown' then
    o := concat_ws('; ', o, 'said yes to emails from you' || coalesce(' on ' || public.contact_day((g.consent_at at time zone 'Pacific/Auckland')::date), '') || coalesce(' (' || nullif(btrim(g.consent_source), '') || ')', '')); end if;
  return coalesce(o, '');
end $$;
revoke all on function public.person_join_words(uuid, uuid) from public, anon, authenticated;

-- what a goal wants, in words
create function public.want_words(w public.crm_profiles) returns text language sql stable set search_path = public as $$
  select concat_ws('; ', 'motivation ' || nullif(btrim(w.motivation), ''), 'timeframe ' || nullif(btrim(w.timeframe), ''), 'price hopes $' || to_char(w.price_expectation, 'FM999,999,999'),
    'price from $' || to_char(w.price_min, 'FM999,999,999'), 'price to $' || to_char(w.price_max, 'FM999,999,999'), 'areas ' || nullif(array_to_string(w.suburbs, ', '), ''),
    'bedrooms at least ' || w.bedrooms_min, 'note ' || nullif(btrim(coalesce(nullif(w.criteria->>'note', ''), w.notes, '')), ''))
$$;
revoke all on function public.want_words(public.crm_profiles) from public, anon, authenticated;

-- on the home kept already: the same person, or the same email, on that file now or taken off it
-- (p_live: only counting people still on it, not one Tim took off)
create function public.home_person_there(p_keep uuid, p_row uuid, p_live boolean default false) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.property_people g join public.property_people k on k.property_id = p_keep
    where g.id = p_row and (not p_live or k.role <> 'former') and ((g.contact_id is not null and k.contact_id = g.contact_id) or (btrim(g.email) <> '' and lower(btrim(k.email)) = lower(btrim(g.email)))
      or (btrim(g.legal_name) <> '' and public.norm_name(k.legal_name) = public.norm_name(g.legal_name) and (btrim(g.email) = '' or btrim(k.email) = ''))
      or (k.role = 'former' and btrim(g.legal_name) <> '' and public.norm_name(g.legal_name) in (public.norm_name(k.legal_name), public.norm_name(k.pref_name)))   -- taken off: known by name alone, or they come back
      or (k.role = 'former' and btrim(g.pref_name) <> '' and public.norm_name(g.pref_name) in (public.norm_name(k.legal_name), public.norm_name(k.pref_name)))))
$$;
revoke all on function public.home_person_there(uuid, uuid, boolean) from public, anon, authenticated;

-- an appointment's email opens the file it is on (002, 073). So the other home's appointment never comes across for someone Tim took off the
-- one he keeps: who that is, or ''
create function public.home_appointment_off(p_keep uuid, p_go uuid) returns text language sql stable security definer set search_path = public as $$
  select coalesce(string_agg(distinct coalesce(nullif(btrim(l.contact_name), ''), btrim(l.contact_email)), ' and '), '') from public.prelistings l
   where l.property_id = p_go and btrim(coalesce(l.contact_email, '')) <> ''
     and exists (select 1 from public.property_people k where k.property_id = p_keep and k.role = 'former' and (lower(btrim(k.email)) = lower(btrim(l.contact_email))
       or k.contact_id in (select x.contact_id from public.person_links x where x.source = 'prelisting' and x.source_id = l.id)
       or (btrim(coalesce(l.contact_name, '')) <> '' and public.norm_name(l.contact_name) in (public.norm_name(k.legal_name), public.norm_name(k.pref_name)))))
     and not exists (select 1 from public.property_people k where k.property_id = p_keep and k.role <> 'former' and (lower(btrim(k.email)) = lower(btrim(l.contact_email))
       or k.contact_id in (select x.contact_id from public.person_links x where x.source = 'prelisting' and x.source_id = l.id)))
$$;
revoke all on function public.home_appointment_off(uuid, uuid) from public, anon, authenticated;

create function public.home_block_short(p_id uuid) returns text language sql stable security definer set search_path = public as $$
  select regexp_replace(public.property_remove_block(p_id), ', so (this file|it) can''t be removed$', '')
$$;
revoke all on function public.home_block_short(uuid) from public, anon, authenticated;

-- ───── one side of a pair: its name, a few lines, how much is on it, and what is formal about it ─────
create function public.double_side(p_kind text, p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.crm_contacts; p public.properties; l public.leads; o text[] := '{}'; w int := 0; n int; k int; f text := ''; s text; t record;
begin
  if p_kind = 'person' then
    select * into c from public.crm_contacts where id = p_id;
    for t in select m.value, m.kind, m.opted_out_at from public.crm_contact_methods m where m.contact_id = p_id and m.kind in ('mobile', 'phone') order by m.is_primary desc, m.created_at, m.id loop o := o || (t.value || case when t.opted_out_at is not null then ' (opted out)' else '' end); w := w + 1; end loop;
    if w = 0 then o := o || 'No phone number'::text; end if; n := w;
    for t in select m.value, m.opted_out_at from public.crm_contact_methods m where m.contact_id = p_id and m.kind = 'email' order by m.is_primary desc, m.created_at, m.id loop o := o || (t.value || case when t.opted_out_at is not null then ' (opted out)' else '' end); w := w + 1; end loop;
    if w = n then o := o || 'No email'::text; end if;
    select count(distinct x.property_id), min(split_part(q.address, ',', 1)) into n, s from public.crm_property_links x join public.properties q on q.id = x.property_id where x.contact_id = p_id and x.is_current and x.role in ('owner', 'vendor') and btrim(q.address) <> '';
    if n > 0 then o := o || (case when n = 1 then 'Owns ' || btrim(s) else 'Owns ' || n || ' homes' end); w := w + n; end if;
    select count(distinct x.property_id), min(split_part(q.address, ',', 1)) into n, s from public.property_people x join public.properties q on q.id = x.property_id where x.role <> 'former' and x.contact_id = p_id and not public.property_is_removed(x.property_id);
    if n > 0 then o := o || (case when n = 1 then 'On the file for ' || coalesce(nullif(btrim(s), ''), 'a home with no address yet') else 'On ' || n || ' property files' end); w := w + n * 2; end if;
    select count(*) into n from public.person_links x where x.contact_id = p_id and x.source = 'lawyer_link'; if n > 0 then o := o || ('Lawyer on ' || public.double_n(n, 'file', 'files')); w := w + n; end if;
    select count(*) filter (where g.status = 'open'), count(*) into n, k from public.leads g where g.contact_id = p_id or g.id in (select x.lead_id from public.lead_people x where x.contact_id = p_id);
    if n > 0 then o := o || public.double_n(n, 'open goal', 'open goals'); end if; if k > n then o := o || public.double_n(k - n, 'closed goal', 'closed goals'); end if; w := w + k * 2;
    select count(distinct x.communication_id) into n from public.crm_communication_links x where x.contact_id = p_id; if n > 0 then o := o || public.double_n(n, 'call or visit', 'calls and visits'); w := w + n; end if;
    if btrim(coalesce(c.notes, '')) <> '' then o := o || '1 note'::text; w := w + 1; end if;
    select count(*) into n from public.property_documents x where x.contact_id = p_id and x.archived_at is null; if n > 0 then o := o || public.double_n(n, 'photo or document', 'photos and documents'); w := w + n; end if;
    if exists (select 1 from public.report_signups x where x.contact_id = p_id) then o := o || 'Signed up on the sales report'::text; w := w + 1; end if;
    select count(*) into n from public.area_reports x where x.contact_id = p_id; if n > 0 then o := o || public.double_n(n, 'area report', 'area reports'); w := w + n; end if;
    if c.marketing_consent = 'opted_out' then o := o || 'No emails from you'::text; end if;
    if c.status = 'do_not_contact' then o := o || 'Do not contact'::text; elsif c.status = 'deceased' then o := o || 'Has died'::text; end if;
    f := public.person_formal(p_id); if f <> '' then o := o || (upper(left(f, 1)) || substr(f, 2)); w := w + 5; end if;
    return jsonb_build_object('id', p_id, 'name', public.person_shown(p_id), 'lines', to_jsonb(o), 'weight', w, 'formal', f);
  elsif p_kind = 'home' then
    select * into p from public.properties where id = p_id;
    if p.profile_only then o := o || 'From a goal, not a property file yet'::text; else w := w + 2; end if;
    select count(*) filter (where d.kind = 'Photo'), count(*) filter (where d.kind is distinct from 'Photo') into n, k from public.property_documents d where d.property_id = p_id and d.archived_at is null;
    o := o || (case when n = 0 then 'No photos' else public.double_n(n, 'photo', 'photos') end); if k > 0 then o := o || public.double_n(k, 'document', 'documents'); end if; w := w + n + k;
    select count(*) into n from public.property_people x where x.property_id = p_id and x.role <> 'former'; if n > 0 then o := o || public.double_n(n, 'person', 'people'); w := w + n; end if;
    select count(*) filter (where g.status = 'open'), count(*) into n, k from public.leads g where g.property_id = p_id;
    if n > 0 then o := o || public.double_n(n, 'open goal', 'open goals'); end if; if k > n then o := o || public.double_n(k - n, 'closed goal', 'closed goals'); end if; w := w + k * 2;
    select count(*) into n from public.first_visits x where x.property_id = p_id; if n > 0 then o := o || public.double_n(n, 'First visit', 'First visits'); w := w + n * 3; end if;
    select count(*) into n from public.appraisal_views x where x.property_id = p_id and x.status <> 'sent' and not exists (select 1 from public.record_shelf r where r.kind = 'appraisal' and r.record_id = x.id and r.state = 'removed'); if n > 0 then o := o || public.double_n(n, 'draft appraisal', 'draft appraisals'); w := w + n * 2; end if;
    select count(*) into n from public.agreements x where x.property_id = p_id and x.status = 'draft' and x.sent_at is null; if n > 0 then o := o || public.double_n(n, 'draft agreement', 'draft agreements'); w := w + n * 2; end if;
    if public.home_holds(p_id, 'buyers') then o := o || 'Buyer plan'::text; w := w + 2; end if;
    select count(*) into n from public.area_reports x where x.property_id = p_id; if n > 0 then o := o || public.double_n(n, 'area report', 'area reports'); w := w + n; end if;
    select count(distinct x.communication_id) into n from public.crm_communication_links x where x.property_id = p_id; if n > 0 then o := o || public.double_n(n, 'call or visit', 'calls and visits'); w := w + n; end if;
    f := public.home_block_short(p_id); if f <> '' then o := o || f; w := w + 20; end if;
    return jsonb_build_object('id', p_id, 'name', btrim(p.address), 'lines', to_jsonb(o), 'weight', w, 'formal', f, 'file', not p.profile_only);
  end if;
  select * into l from public.leads where id = p_id;
  o := o || ('Started ' || public.shelf_day(l.created_at));
  if btrim(l.came_from) <> '' then o := o || left(l.came_from, 80); end if;
  select x.title, x.due_at into t from public.crm_tasks x where x.lead_id = p_id and x.done_at is null;
  if found then o := o || ('Next step: ' || left(t.title, 80) || coalesce(', ' || public.shelf_day(t.due_at), '')); w := w + 2; else o := o || 'No next step'::text; end if;
  select count(*) into n from public.lead_people x where x.lead_id = p_id; if n > 0 then o := o || public.double_n(n, 'person', 'people'); w := w + n; end if;
  select count(distinct x.communication_id) into n from public.crm_communication_links x where x.lead_id = p_id; if n > 0 then o := o || public.double_n(n, 'call or visit', 'calls and visits'); w := w + n; end if;
  select count(*) into n from public.crm_tasks x where x.lead_id = p_id and x.done_at is not null; if n > 0 then o := o || public.double_n(n, 'step done', 'steps done'); w := w + n; end if;
  select count(*) + case when btrim(l.notes) <> '' then 1 else 0 end into n from public.property_notes x where x.lead_id = p_id and x.removed_at is null; if n > 0 then o := o || public.double_n(n, 'note', 'notes'); w := w + n; end if;
  select count(*) into n from public.area_reports x where x.lead_id = p_id; if n > 0 then o := o || public.double_n(n, 'area report', 'area reports'); w := w + n; end if;
  if exists (select 1 from public.crm_profiles x where x.lead_id = p_id and public.want_words(x) <> '') then o := o || 'What they want is filled in'::text; w := w + 2; end if;
  if l.lockedon_added_at is not null then o := o || 'Added to LockedOn'::text; w := w + 1; end if;
  return jsonb_build_object('id', p_id, 'name', public.person_shown(l.contact_id), 'goal', l.kind, 'place', coalesce(nullif(btrim((select q.address from public.properties q where q.id = l.property_id)), ''), btrim(l.place)), 'lines', to_jsonb(o), 'weight', w, 'formal', '');
end $$;
revoke all on function public.double_side(text, uuid) from public, anon, authenticated;

-- ───── keeping this one: whether it can be, and if so what moves, what stays, and the emails that come with it ─────
create function public.double_plan(p_kind text, p_keep uuid, p_go uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare m text[] := '{}'; s text[] := '{}'; e text[] := '{}'; no text := ''; x text; n int; k int; kn text; gc public.crm_contacts; kc public.crm_contacts; kp public.properties; gp public.properties; gl public.leads; kl public.leads; r record; formal boolean; came text[]; had text[];
begin
  if p_kind = 'person' then
    kn := public.person_shown(p_keep);
    if public.person_formal(p_go) <> '' then no := 'The other record ' || public.person_formal(p_go) || ', so that one must be kept'; end if;
    select * into gc from public.crm_contacts where id = p_go; select * into kc from public.crm_contacts where id = p_keep;
    if btrim(coalesce(gc.notes, '')) <> '' then m := m || 'the note'::text; end if;
    select count(*) filter (where q.kind in ('mobile', 'phone')), count(*) filter (where q.kind = 'email') into n, k from public.crm_contact_methods q where q.contact_id = p_go
       and not exists (select 1 from public.crm_contact_methods z where z.contact_id = p_keep and z.value_norm = q.value_norm and (z.kind = q.kind or (z.kind in ('mobile', 'phone') and q.kind in ('mobile', 'phone'))));
    if n > 0 then m := m || public.double_n(n, 'number', 'numbers'); end if; if k > 0 then m := m || public.double_n(k, 'email', 'emails'); end if;
    select count(*) into n from public.leads g where g.contact_id = p_go or g.id in (select y.lead_id from public.lead_people y where y.contact_id = p_go); if n > 0 then m := m || public.double_n(n, 'goal', 'goals'); end if;
    select count(distinct y.communication_id) into n from public.crm_communication_links y where y.contact_id = p_go; if n > 0 then m := m || public.double_n(n, 'call or visit', 'calls and visits'); end if;
    select count(*) into n from public.crm_tasks y where y.contact_id = p_go and y.lead_id is null and y.done_at is null; if n > 0 then m := m || public.double_n(n, 'next step', 'next steps'); end if;
    if exists (select 1 from public.crm_profiles y where y.contact_id = p_go and y.lead_id is null and public.want_words(y) <> '') then m := m || 'what they want'::text; end if;
    select count(*) into n from public.property_documents y where y.contact_id = p_go; if n > 0 then m := m || public.double_n(n, 'photo or document', 'photos and documents'); end if;
    select count(distinct y.property_id) into n from public.crm_property_links y where y.contact_id = p_go and y.is_current; if n > 0 then m := m || public.double_n(n, 'home they are linked to', 'homes they are linked to'); end if;
    select count(*) into n from public.crm_relationships y where (y.from_contact_id = p_go and y.to_contact_id <> p_keep) or (y.to_contact_id = p_go and y.from_contact_id <> p_keep); if n > 0 then m := m || public.double_n(n, 'person around them', 'people around them'); end if;
    select count(*) into n from public.area_reports y where y.contact_id = p_go; if n > 0 then m := m || public.double_n(n, 'area report', 'area reports'); end if;
    if exists (select 1 from public.report_signups y where y.contact_id = p_go) then m := m || 'the sales report sign-up'::text; end if;
    if public.person_join_words(p_go, p_keep) <> '' then s := s || ('Where the two differ, ' || kn || ' keeps what is there and the other goes in the notes: ' || public.person_join_words(p_go, p_keep) || '.'); end if;
    if gc.marketing_consent = 'opted_out' or kc.marketing_consent = 'opted_out' or (kc.marketing_consent = 'opted_in' and (gc.status = 'do_not_contact' or exists (select 1 from public.crm_contact_methods y where y.contact_id = p_go and y.kind = 'email' and y.opted_out_at is not null))) or (gc.status = 'do_not_contact' and kc.status = 'deceased') then s := s || 'One of them said no to emails from you, so that stays a no.'::text; end if;
    if 'deceased' in (gc.status, kc.status) then s := s || 'Stays marked as having died.'::text; elsif 'do_not_contact' in (gc.status, kc.status) then s := s || 'Stays marked do not contact.'::text; end if;
    for r in select split_part(q.address, ',', 1) ad from public.property_people y join public.property_people z on z.property_id = y.property_id and z.contact_id = p_keep and z.role <> 'former' join public.properties q on q.id = y.property_id where y.contact_id = p_go and y.role <> 'former' group by q.address order by q.address loop
      s := s || ('Both are on the file for ' || coalesce(nullif(btrim(r.ad), ''), 'a home with no address yet') || ', so it lists the same person twice until you take one off there.'); end loop;
    e := array(select distinct q.value_norm from public.crm_contact_methods q where q.contact_id in (p_go, p_keep) and q.kind = 'email' and coalesce(q.value_norm, '') <> '' and q.got is distinct from 'found' order by 1);   -- as qa_mine reads them
  elsif p_kind = 'home' then
    select * into gp from public.properties where id = p_go; select * into kp from public.properties where id = p_keep;
    x := public.home_block_short(p_go);
    if x <> '' then no := x || ' (the other one), so that one must be kept';
    elsif kp.profile_only and not gp.profile_only then no := 'The other one is a property file, so that one must be kept';
    elsif public.home_holds(p_go, 'agreement') and not public.home_holds(p_keep, 'agreement') then no := 'The other one has a draft agreement, so that one must be kept';   -- these three write onto their own file as they are saved
    elsif public.home_holds(p_go, 'visit') and not public.home_holds(p_keep, 'visit') then no := 'The other one has a First visit or rooms, so that one must be kept';
    elsif public.home_holds(p_go, 'check') and not public.home_holds(p_keep, 'check') then no := 'The other one has a disclosures check, so that one must be kept';
    elsif public.home_holds(p_go, 'buyers') and not public.home_holds(p_keep, 'buyers') then no := 'The other one has a buyer plan, so that one must be kept'; end if;
    formal := public.property_remove_block(p_keep) <> '';
    select count(*) filter (where d.kind = 'Photo'), count(*) filter (where d.kind is distinct from 'Photo') into n, k from public.property_documents d where d.property_id = p_go;
    if n > 0 then m := m || public.double_n(n, 'photo', 'photos'); end if; if k > 0 then m := m || public.double_n(k, 'document', 'documents'); end if;
    select count(*) into n from public.leads g where g.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'goal', 'goals'); end if;
    select count(*) into n from public.property_people y where y.property_id = p_go and y.role <> 'former' and not public.home_person_there(p_keep, y.id);
    if n > 0 then m := m || public.double_n(n, 'person', 'people'); if formal then s := s || 'People come across as a contact, not an owner, because this file has something signed or sent.'::text; end if; end if;
    select string_agg(coalesce(nullif(btrim(y.legal_name), ''), nullif(btrim(y.pref_name), ''), y.email), ' and ' order by y.position), count(*) into x, n from public.property_people y where y.property_id = p_go and y.role <> 'former' and public.home_person_there(p_keep, y.id, true);
    if x is not null then s := s || (x || case when n = 1 then ' is already on the one you keep, so is not added again.' else ' are already on the one you keep, so are not added again.' end); end if;
    select string_agg(coalesce(nullif(btrim(y.legal_name), ''), nullif(btrim(y.pref_name), ''), y.email), ' and ' order by y.position), count(*) into x, n from public.property_people y where y.property_id = p_go and y.role <> 'former' and public.home_person_there(p_keep, y.id) and not public.home_person_there(p_keep, y.id, true);
    if x is not null then s := s || (x || case when n = 1 then ' was taken off the one you keep, so is not added again.' else ' were taken off the one you keep, so are not added again.' end); end if;
    -- a way to reach someone that only the other file has is said, never added for him: an email on a file opens it
    for r in select coalesce(nullif(btrim(g.legal_name), ''), nullif(btrim(g.pref_name), ''), 'Someone on both') nm, case when btrim(coalesce(g.email, '')) <> '' and not bool_or(btrim(coalesce(z.email, '')) <> '') then btrim(g.email) end em,
               case when btrim(coalesce(g.phone, '')) <> '' and not bool_or(btrim(coalesce(z.phone, '')) <> '') then btrim(g.phone) end ph
               from public.property_people g join public.property_people z on z.property_id = p_keep and z.role <> 'former' and ((g.contact_id is not null and z.contact_id = g.contact_id) or (btrim(g.email) <> '' and lower(btrim(z.email)) = lower(btrim(g.email)))
                 or (btrim(g.legal_name) <> '' and public.norm_name(z.legal_name) = public.norm_name(g.legal_name) and (btrim(g.email) = '' or btrim(z.email) = '')))
              where g.property_id = p_go and g.role <> 'former' group by g.id, g.legal_name, g.pref_name, g.email, g.phone, g.position order by g.position, g.id loop
      if r.em is not null or r.ph is not null then s := s || ('For ' || r.nm || ', the one you keep has no ' || concat_ws(' or ', case when r.em is not null then 'email' end, case when r.ph is not null then 'phone number' end) || '. The other one has ' || concat_ws(' and ', r.em, r.ph) || ': add it yourself if you want it there.'); end if;
    end loop;
    select count(distinct y.communication_id) into n from public.crm_communication_links y where y.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'call or visit', 'calls and visits'); end if;
    select count(*) into n from public.crm_tasks y where y.property_id = p_go and y.lead_id is null and y.done_at is null; if n > 0 then m := m || public.double_n(n, 'next step', 'next steps'); end if;
    if exists (select 1 from public.crm_profiles y where y.property_id = p_go and public.want_words(y) <> '') then m := m || 'what they want'::text; end if;
    select count(*) into n from public.qa_answers x1 where x1.property_id = p_go and not exists (select 1 from public.qa_answers y where y.property_id = p_keep and y.question_key = x1.question_key and y.contact_id is not distinct from x1.contact_id);
    if n > 0 then m := m || public.double_n(n, 'answer you filled in', 'answers you filled in'); end if;
    select count(*) into n from public.qa_answers x1 where x1.property_id = p_go and exists (select 1 from public.qa_answers y where y.property_id = p_keep and y.question_key = x1.question_key and y.contact_id is not distinct from x1.contact_id);
    if n > 0 then s := s || (case when n = 1 then 'One answer is on both. The other one''s stays' else n || ' answers are on both. The other one''s stay' end || ' on the file in Removed.'); end if;
    select count(*) into n from public.appraisal_views y where y.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'draft appraisal', 'draft appraisals'); end if;
    select count(*) into n from public.area_reports y where y.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'area report', 'area reports'); end if;
    -- only one of these to a home: the one kept keeps its own
    if no = '' and public.home_holds(p_go, 'buyers') then s := s || 'Both have a buyer plan. The other one''s stays on the file in Removed.'::text; end if;
    if no = '' and public.home_holds(p_go, 'visit') then s := s || 'Both have a First visit or rooms. The other one''s stay on the file in Removed.'::text; end if;
    if no = '' and exists (select 1 from public.agreements y where y.property_id = p_go) then s := s || 'Both have an agreement started. The other one''s draft stays on the file in Removed.'::text; end if;
    if exists (select 1 from public.prelistings y where y.property_id = p_go) then
      if public.home_holds(p_keep, 'appointment') then s := s || 'Both have an appointment. The other one''s stays on the file in Removed.'::text;
      elsif public.home_appointment_off(p_keep, p_go) <> '' then s := s || ('The other one''s appointment is with ' || public.home_appointment_off(p_keep, p_go) || ', who was taken off the one you keep, so it stays on the file in Removed.');
      else m := m || 'the appointment'::text; came := array(select lower(btrim(y.contact_email)) from public.prelistings y where y.property_id = p_go and btrim(coalesce(y.contact_email, '')) <> '' and y.status <> 'closed' and y.created_at >= coalesce(kp.cycle_at, '-infinity')); end if; end if;
    -- who could open the one he keeps once signed in: said whenever the join adds an email to it, by a person or by the appointment
    had := array(select lower(btrim(y.email)) from public.property_people y where y.property_id = p_keep and y.role <> 'former' and btrim(coalesce(y.email, '')) <> '' union select lower(btrim(y.contact_email)) from public.prelistings y where y.property_id = p_keep and btrim(coalesce(y.contact_email, '')) <> '' and y.status <> 'closed' and y.created_at >= coalesce(kp.cycle_at, '-infinity'));
    came := coalesce(came, '{}') || array(select lower(btrim(y.email)) from public.property_people y where y.property_id = p_go and y.role <> 'former' and btrim(coalesce(y.email, '')) <> '' and not public.home_person_there(p_keep, y.id));
    if not came <@ had then e := array(select distinct x1 from unnest(had || came) x1 order by 1); end if;
    if no = '' and public.home_holds(p_go, 'check') then s := s || 'Both have a disclosures check. The other one''s stays on the file in Removed.'::text; end if;
    select count(*) into n from public.timeline_steps t join public.property_timelines tl on tl.id = t.timeline_id where tl.property_id = p_go;
    if n > 0 then s := s || ('Each has its own timeline. The other one''s, with ' || public.double_n(n, 'step', 'steps') || ', stays on the file in Removed.'); end if;
    if exists (select 1 from public.property_fact_values y where y.property_id = p_go) or exists (select 1 from public.council_lookups y where y.property_id = p_go) or gp.found <> '{}'::jsonb
       or gp.description <> '{}'::jsonb or gp.disclosures <> '{}'::jsonb or btrim(coalesce(gp.title_ref, '')) <> '' then
      s := s || 'The facts about the home (rooms, title, council details) stay as they are on the one you keep. The other one''s stay on the file in Removed.'::text; end if;
    if public.sales_prop_key(gp.address) is not null and public.sales_prop_key(kp.address) is null and exists (select 1 from public.property_notes y where y.prop_key = public.sales_prop_key(gp.address) and y.removed_at is null) then
      s := s || 'The one you keep has no suburb. Its notes are kept under the full address, so add the suburb to see them there.'::text; end if;
  else
    select * into gl from public.leads where id = p_go; select * into kl from public.leads where id = p_keep;
    if btrim(gl.notes) <> '' or btrim(gl.said) <> '' then m := m || 'the notes'::text; end if;
    select count(*) into n from public.property_notes y where y.lead_id = p_go; if n > 0 then m := m || public.double_n(n, 'note about the home', 'notes about the home'); end if;
    select count(distinct y.communication_id) into n from public.crm_communication_links y where y.lead_id = p_go; if n > 0 then m := m || public.double_n(n, 'call or visit', 'calls and visits'); end if;
    select count(*) into n from public.crm_tasks y where y.lead_id = p_go and y.done_at is not null; if n > 0 then m := m || public.double_n(n, 'step done', 'steps done'); end if;
    if exists (select 1 from public.crm_tasks y where y.lead_id = p_go and y.done_at is null) then
      if exists (select 1 from public.crm_tasks y where y.lead_id = p_keep and y.done_at is null) then s := s || 'Both have a next step. The one you keep stays, and the other goes in the notes.'::text; else m := m || 'the next step'::text; end if; end if;
    select count(*) into n from public.lead_people y where y.lead_id = p_go and not exists (select 1 from public.lead_people z where z.lead_id = p_keep and z.contact_id = y.contact_id); if n > 0 then m := m || public.double_n(n, 'more person', 'more people'); end if;
    if exists (select 1 from public.crm_profiles y where y.lead_id = p_go and public.want_words(y) <> '') then
      if exists (select 1 from public.crm_profiles y where y.lead_id = p_keep) then s := s || 'Both say what they want. The one you keep stays, and the other goes in the notes.'::text; else m := m || 'what they want'::text; end if; end if;
    select count(*) into n from public.area_reports y where y.lead_id = p_go; if n > 0 then m := m || public.double_n(n, 'area report', 'area reports'); end if;
    if gl.lockedon_added_at is not null then s := s || 'Nothing on LockedOn changes.'::text; end if;
  end if;
  if no = '' then
    x := public.double_strangers(p_kind, p_go);
    if x <> '' then no := 'The other one is also used by something newer that joining doesn''t know about yet (' || x || '), so it can''t be joined into this one'; end if;
  end if;
  return jsonb_build_object('ok', no = '', 'why', no, 'moves', to_jsonb(m), 'stays', to_jsonb(s), 'emails', to_jsonb(e));
end $$;

-- a home holds one of these: a First visit with its rooms, an agreement, an appointment, a disclosures check, a buyer plan
create function public.home_holds(p_id uuid, p_what text) returns boolean language sql stable security definer set search_path = public as $$
  select case p_what when 'visit' then exists (select 1 from public.first_visits x where x.property_id = p_id) or exists (select 1 from public.property_rooms x where x.property_id = p_id)
    when 'agreement' then exists (select 1 from public.agreements x where x.property_id = p_id) when 'appointment' then exists (select 1 from public.prelistings x where x.property_id = p_id)
    when 'check' then exists (select 1 from public.property_inspections x where x.property_id = p_id) when 'buyers' then public.buyer_plan_there(p_id) else true end
$$;
revoke all on function public.double_plan(text, uuid, uuid), public.home_holds(uuid, text) from public, anon, authenticated;

-- ───── the page's three reads and writes ─────
create function public.agent_doubles() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return jsonb_build_object(
    'pairs', coalesce((select jsonb_agg(jsonb_build_object('kind', d.kind, 'a', d.a, 'b', d.b, 'why', d.why) || public.double_names(d.kind, d.a, d.b)
      order by array_position(array['person', 'home', 'goal'], d.kind), public.double_names(d.kind, d.a, d.b)->>'a_name', d.a, d.b) from public.doubles_pairs() d), '[]'::jsonb),
    'told', coalesce((select jsonb_agg(jsonb_build_object('kind', t.kind, 'a', t.a, 'b', t.b, 'at', t.told_at) || public.double_names(t.kind, t.a, t.b) order by t.told_at desc) from public.doubles_told_apart t
      where public.double_live(t.kind, t.a) and public.double_live(t.kind, t.b)), '[]'::jsonb));
end $$;

create function public.double_names(p_kind text, p_a uuid, p_b uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select case p_kind when 'person' then jsonb_build_object('a_name', public.person_shown(p_a), 'b_name', public.person_shown(p_b))
    when 'home' then jsonb_build_object('a_name', (select btrim(address) from public.properties where id = p_a), 'b_name', (select btrim(address) from public.properties where id = p_b))
    else (select jsonb_build_object('a_name', public.person_shown(x.contact_id), 'b_name', public.person_shown(y.contact_id), 'goal', x.kind, 'place', coalesce(nullif(btrim((select q.address from public.properties q where q.id = x.property_id)), ''), btrim(x.place)))
            from public.leads x, public.leads y where x.id = p_a and y.id = p_b) end
$$;
create function public.double_live(p_kind text, p_id uuid) returns boolean language sql stable security definer set search_path = public as $$
  select case p_kind when 'person' then exists (select 1 from public.crm_contacts where id = p_id and archived_at is null)
    when 'home' then exists (select 1 from public.properties where id = p_id) and not public.property_is_removed(p_id) else exists (select 1 from public.leads where id = p_id and status = 'open') end
$$;
revoke all on function public.agent_doubles() from public, anon;
revoke all on function public.double_names(text, uuid, uuid), public.double_live(text, uuid) from public, anon, authenticated;
grant execute on function public.agent_doubles() to authenticated;

create function public.agent_double_get(p_kind text, p_a uuid, p_b uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare a1 uuid := least(p_a, p_b); b1 uuid := greatest(p_a, p_b); w text; sa jsonb; sb jsonb; pa jsonb; pb jsonb; stop text := '';
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_kind is null or p_kind not in ('person', 'home', 'goal') then raise exception 'Unknown kind'; end if;
  select d.why into w from public.doubles_pairs() d where d.kind = p_kind and d.a = a1 and d.b = b1;
  if w is null then return jsonb_build_object('state', 'gone'); end if;   -- joined, told apart, removed or put right since
  sa := public.double_side(p_kind, a1); sb := public.double_side(p_kind, b1);
  pa := public.double_plan(p_kind, a1, b1); pb := public.double_plan(p_kind, b1, a1);
  if sa->>'formal' <> '' and sb->>'formal' <> '' then
    stop := case p_kind when 'person' then 'These two can''t be joined, because both have something that has to stay as it is. ' || (sa->>'name') || ' ' || (sa->>'formal') || ', and ' || case when sa->>'name' = sb->>'name' then 'the other record' else sb->>'name' end || ' ' || (sb->>'formal') || '.'
      else 'These two can''t be joined, because both have something signed or sent. The first: ' || (sa->>'formal') || '. The second: ' || (sb->>'formal') || '.' end;
  elsif pa->>'ok' = 'false' and pb->>'ok' = 'false' then   -- each must be the one kept, for its own reason
    stop := 'These two can''t be joined. To keep the first: ' || lower(left(pa->>'why', 1)) || substr(pa->>'why', 2) || '. To keep the second: ' || lower(left(pb->>'why', 1)) || substr(pb->>'why', 2) || '.';
  end if;
  return jsonb_build_object('state', 'ready', 'kind', p_kind, 'why', w, 'stop', stop, 'a', sa || jsonb_build_object('keep', pa), 'b', sb || jsonb_build_object('keep', pb),
    'seen', md5(public.double_mark(p_kind, a1) || public.double_mark(p_kind, b1) || pa::text || pb::text));
end $$;
revoke all on function public.agent_double_get(text, uuid, uuid) from public, anon;
grant execute on function public.agent_double_get(text, uuid, uuid) to authenticated;

-- "Not the same" (p_on true), and its undo (false)
create function public.agent_double_tell(p_kind text, p_a uuid, p_b uuid, p_on boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare a1 uuid := least(p_a, p_b); b1 uuid := greatest(p_a, p_b);
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_kind is null or p_kind not in ('person', 'home', 'goal') then raise exception 'Unknown kind'; end if;
  if a1 is null or b1 is null or a1 = b1 or p_on is null then raise exception 'Nothing to save'; end if;
  if p_on then
    if not public.double_live(p_kind, a1) or not public.double_live(p_kind, b1) then raise exception 'One of these is gone. Go back to the list'; end if;
    insert into public.doubles_told_apart (kind, a, b, told_by) values (p_kind, a1, b1, left(coalesce(auth.jwt()->>'email', ''), 254)) on conflict do nothing;
  else
    delete from public.doubles_told_apart where kind = p_kind and a = a1 and b = b1;
  end if;
  return jsonb_build_object('kind', p_kind, 'a', a1, 'b', b1, 'on', p_on);
end $$;
revoke all on function public.agent_double_tell(text, uuid, uuid, boolean) from public, anon;
grant execute on function public.agent_double_tell(text, uuid, uuid, boolean) to authenticated;

-- ───── replaced, each from its last file (lines added or changed marked 097) ─────
-- the last part of 063's lead_person_join, word for word but for the lines marked 097: everything a person has that isn't one goal's. Once per
-- pair: a record already marked as joined to this person is left alone (joining a person's goals one by one then never writes notes twice).
create function public.person_join_rest(p_lead uuid, p_dup uuid, p_target uuid) returns void language plpgsql security definer set search_path = public as $$
declare l public.leads; w public.crm_profiles; said text; dt text := to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY');
begin
  if exists (select 1 from public.crm_contacts where id = p_dup and custom->>'joined_to' = p_target::text) then return; end if;   -- 097
  select * into l from public.leads where id = p_lead;   -- 097
  -- what they want: a person-level want moves to the target when the target has none of that kind; otherwise it goes onto this goal if
  -- the goal has none; otherwise every filled field is written into the kept person's notes under a dated line, and the row stays on the
  -- archived record (two records can share a name, so the words never name them: "the record joined on <date>")
  for w in select * from public.crm_profiles where contact_id = p_dup and lead_id is null loop
    if not exists (select 1 from public.crm_profiles x where x.contact_id = p_target and x.lead_id is null and x.profile_type = w.profile_type) then
      update public.crm_profiles set contact_id = p_target where id = w.id;
    elsif p_lead is not null and not exists (select 1 from public.crm_profiles x where x.lead_id = p_lead) and w.profile_type = (case when l.kind = 'seller' then 'seller' else 'buyer' end) then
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
  update public.area_reports set contact_id = p_target where contact_id = p_dup;   -- 097
  update public.leads set told_by_contact_id = p_target where told_by_contact_id = p_dup;
  -- 063: their photos and documents come across too (the records; where each file is kept never changes)
  perform set_config('app.person_join', 'on', true);   -- 063
  update public.property_documents set contact_id = p_target where contact_id = p_dup;   -- 063
  perform set_config('app.person_join', 'off', true);   -- 063
  -- the archived record says who it was joined to (its page links there)
  update public.crm_contacts set custom = coalesce(custom, '{}'::jsonb) || jsonb_build_object('joined_to', p_target) where id = p_dup;
end $$;
revoke all on function public.person_join_rest(uuid, uuid, uuid) from public, anon, authenticated;

-- lead_person_join, from 063
create or replace function public.lead_person_join(p_lead uuid, p_dup uuid, p_target uuid) returns void language plpgsql security definer set search_path = public as $$
declare d public.lead_people; t public.lead_people; l public.leads; gone boolean;   -- 097: w, said and dt went with the last part
begin
  if p_lead is null or p_dup is null or p_target is null or p_dup = p_target then return; end if;
  perform 1 from public.crm_contacts where id in (p_dup, p_target) order by id for update;   -- 063: a file being filed with either waits for the join, and the join for it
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
  perform public.person_join_rest(p_lead, p_dup, p_target);   -- 097: the same lines, now a function of their own
end $$;

create or replace function public.home_joined_to(p_id uuid) returns uuid language plpgsql volatile security definer set search_path = public as $$
begin
  if not public.is_agent() then return null; end if;   -- only Tim files things on a file that could be joined; the system files signed papers, and those stop a join
  perform 1 from public.properties where id = p_id for key share;   -- a join of this file finishes first, and is then seen (the same lock the row itself is about to take)
  return (select (s.kept->>'joined_to')::uuid from public.record_shelf s where s.kind = 'property' and s.record_id = p_id and s.state = 'removed' and s.kept ? 'joined_to');
end $$;
revoke all on function public.home_joined_to(uuid) from public, anon;   -- the guard below runs as whoever is filing
grant execute on function public.home_joined_to(uuid) to authenticated, service_role;

-- guard_property_document, from 063
create or replace function public.guard_property_document() returns trigger language plpgsql set search_path = public as $$
declare who text := coalesce(auth.jwt()->>'email', 'system');
begin
  if tg_op = 'DELETE' and old.contact_id is not null then raise exception 'A person''s photos and documents are kept. Remove one with Remove, which archives it'; end if;   -- 063
  if tg_op = 'DELETE' then
    raise exception 'Items on a property file are kept. Remove one with Remove, which archives it';
  end if;
  if tg_op = 'INSERT' and new.property_id is not null and public.home_joined_to(new.property_id) is not null then   -- 097: a photo still on its way to a file that was joined
    raise exception 'This property file was joined to %. Add it there', coalesce((select nullif(btrim(p.address), '') from public.properties p where p.id = public.home_joined_to(new.property_id)), 'another one');   -- 097
  end if;   -- 097
  new.folder := (select k.folder from public.repo_kinds k where k.kind = new.kind);
  if (new.property_id is null) = (new.contact_id is null) then raise exception 'A file sits on one property or with one person'; end if;   -- 063
  if new.contact_id is not null then   -- 063: a person's file (a buyer's photos, screenshots and documents)
    if new.bucket <> 'property-files' or new.source <> 'uploaded' then raise exception 'A person''s file is one added from their page or their goal'; end if;   -- 063
    if new.kind is null or not (new.kind = any (public.repo_person_kinds())) then raise exception 'A person''s file is a photo, a screenshot or a document'; end if;   -- 063
    if new.shared_at is not null then raise exception 'A person''s file is never shared'; end if;   -- 063
    if new.inspection_id is not null then raise exception 'A person''s file is not part of an inspection'; end if;   -- 063
    if new.read_result is not null then raise exception 'A person''s file is kept, not read'; end if;   -- 063
    if tg_op = 'INSERT' and (new.path !~ ('^people/' || new.contact_id::text || '/(photos|docs)/[A-Za-z0-9._-]+$') or new.path ~ '/\.\.?$') then raise exception 'A file must sit in its own person''s folder'; end if;   -- 063
    if new.thumb_path is not null and (new.thumb_path !~ ('^people/' || split_part(new.path, '/', 2) || '/(photos|docs)/[A-Za-z0-9._-]+$') or new.thumb_path ~ '/\.\.?$') then raise exception 'A preview must sit beside its file'; end if;   -- 063
  else   -- 063
  if tg_op = 'INSERT' and new.bucket = 'property-files' and new.path not like 'properties/' || new.property_id::text || '/%' then   -- 097: as it is filed; the path itself never changes (below), and a joined file's stays in the folder it was filed in
    raise exception 'A file must sit in its own property''s folder';
  end if;
  if new.thumb_path is not null and new.thumb_path not like 'properties/' || (case when tg_op = 'UPDATE' and old.bucket = 'property-files' and old.path like 'properties/%/%' then split_part(old.path, '/', 2) else new.property_id::text end) || '/%' then   -- 097: beside its file
    raise exception 'A preview must sit in its own property''s folder';
  end if;
  end if;   -- 063
  if tg_op = 'INSERT' then
    if new.shared_at is not null or new.archived_at is not null then raise exception 'Share or remove an item after it is filed'; end if;
    new.shared_by := null; new.archived_by := null; new.updated_at := now();
    return new;
  end if;
  -- a signed document the system filed is kept exactly as it is
  if old.source = 'generated' and (to_jsonb(new) - 'updated_at' - 'folder') is distinct from (to_jsonb(old) - 'updated_at' - 'folder') then
    raise exception 'A signed document is kept exactly as it was filed';
  end if;
  if new.id <> old.id or new.path <> old.path or new.bucket <> old.bucket or new.source <> old.source
     or (new.property_id is distinct from old.property_id   -- 063 (a file never moves between a property and a person either)
         and not (old.property_id is not null and new.property_id is not null and coalesce(current_setting('app.home_join', true), '') = 'on'))   -- 097: only a join of two files for one home moves it; a signed one never (above)
     or (new.contact_id is distinct from old.contact_id and not (old.contact_id is not null and new.contact_id is not null and coalesce(current_setting('app.person_join', true), '') = 'on'))   -- 063: only "Same person" moves a person's files
     or new.created_at <> old.created_at or new.created_by is distinct from old.created_by
     or new.client_key is distinct from old.client_key or new.inspection_id is distinct from old.inspection_id
     or (old.thumb_path is not null and new.thumb_path is distinct from old.thumb_path)
     or (old.sha256 is not null and new.sha256 is distinct from old.sha256)
     or (old.size_bytes is not null and new.size_bytes is distinct from old.size_bytes)
     or (old.mime_type is not null and new.mime_type is distinct from old.mime_type)
     or (old.taken_at is not null and new.taken_at is distinct from old.taken_at) then
    raise exception 'Where a file is kept, what it is and its fingerprint can''t change';
  end if;
  if new.bucket = 'property-files' and not exists (select 1 from public.repo_kinds k where k.kind = new.kind) then
    raise exception 'Choose a kind from the list';
  end if;
  -- removing unshares it; restoring does not share it again
  if new.archived_at is not null and old.archived_at is null then new.shared_at := null; new.shared_by := null; new.archived_by := who; end if;
  if new.archived_at is null then new.archived_by := null; end if;
  if new.shared_at is not null then
    if new.archived_at is not null then raise exception 'A removed item can''t be shared'; end if;
    if new.bucket <> 'property-files' then raise exception 'Only a file added under Photos and documents can be shared'; end if;
    if not public.repo_shareable(new.kind, new.source) then raise exception 'This kind of item is never shared with the vendors'; end if;
    if old.shared_at is null then new.shared_by := who; else new.shared_at := old.shared_at; new.shared_by := old.shared_by; end if;
  else new.shared_by := null; end if;
  new.updated_at := now();
  return new;
end $$;

-- log_property_document, from 063
create or replace function public.log_property_document() returns trigger language plpgsql security definer set search_path = public as $$
declare who text := coalesce(auth.jwt()->>'email', 'system'); ch jsonb := '{}'::jsonb; k text;
begin
  if tg_op = 'INSERT' then
    insert into public.property_document_events (property_id, contact_id, document_id, actor, kind, detail)   -- 063
    values (new.property_id, new.contact_id, new.id, who, 'added', jsonb_strip_nulls(jsonb_build_object('kind', new.kind, 'name', new.name, 'source', new.source, 'sha256', new.sha256, 'size_bytes', new.size_bytes, 'inspection_id', new.inspection_id)));   -- 063
    return new;
  end if;
  foreach k in array array['kind','title','issued_on','room','caption'] loop
    if (to_jsonb(new)->k) is distinct from (to_jsonb(old)->k) then ch := ch || jsonb_build_object(k, jsonb_build_object('from', to_jsonb(old)->k, 'to', to_jsonb(new)->k)); end if;
  end loop;
  if new.contact_id is distinct from old.contact_id then ch := ch || jsonb_build_object('person', jsonb_build_object('from', old.contact_id, 'to', new.contact_id)); end if;   -- 063: "Same person" moved it
  if new.property_id is distinct from old.property_id then ch := ch || jsonb_build_object('home', jsonb_build_object('from', old.property_id, 'to', new.property_id)); end if;   -- 097: a join moved it
  if ch <> '{}'::jsonb then insert into public.property_document_events (property_id, contact_id, document_id, actor, kind, detail) values (new.property_id, new.contact_id, new.id, who, 'changed', ch); end if;   -- 063
  if old.archived_at is null and new.archived_at is not null then insert into public.property_document_events (property_id, contact_id, document_id, actor, kind, detail) values (new.property_id, new.contact_id, new.id, who, 'archived', jsonb_build_object('was_shared', old.shared_at is not null)); end if;   -- 063
  if old.archived_at is not null and new.archived_at is null then insert into public.property_document_events (property_id, contact_id, document_id, actor, kind) values (new.property_id, new.contact_id, new.id, who, 'restored'); end if;   -- 063
  if old.shared_at is null and new.shared_at is not null then insert into public.property_document_events (property_id, contact_id, document_id, actor, kind) values (new.property_id, new.contact_id, new.id, who, 'shared'); end if;   -- 063
  if old.shared_at is not null and new.shared_at is null and new.archived_at is null then insert into public.property_document_events (property_id, contact_id, document_id, actor, kind) values (new.property_id, new.contact_id, new.id, who, 'unshared'); end if;   -- 063
  return new;
end $$;

-- agent_lead_reopen, from 061
create or replace function public.agent_lead_reopen(p_id uuid) returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if exists (select 1 from public.leads x where x.id = p_id and (x.closed_reason = 'joined' or x.joined is not null)) then raise exception 'This goal was joined to another one, so it stays closed'; end if;   -- 097
  -- 061 (review F6): no open goal with a person who can't be opened or connected
  if exists (select 1 from public.lead_people x join public.crm_contacts c on c.id = x.contact_id where x.lead_id = p_id and c.archived_at is not null) then raise exception 'Bring % back from Archived first', (select coalesce(nullif(c.display_name, ''), c.legal_name, 'this person') from public.lead_people x join public.crm_contacts c on c.id = x.contact_id where x.lead_id = p_id and c.archived_at is not null order by x.connect_first desc limit 1); end if;   -- 061
  update public.leads set status = 'open', closed_at = null, closed_reason = null, closed_note = '' where id = p_id and status = 'closed';
  if not found then raise exception 'Lead not found, or not closed'; end if;
  perform public.lead_stamp_connected(p_id);   -- 061 (T1): reopened with a person to connect with first who is a contact: connected
  return (select to_jsonb(x) from public.leads x where x.id = p_id);
end $$;

-- agent_property_shelve, from 096
create or replace function public.agent_property_shelve(p_id uuid, p_action text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.properties; s public.record_shelf; me text := coalesce(auth.jwt()->>'email', ''); why text; addr text; other text; n integer := 0; went jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_action is null or p_action not in ('remove', 'restore') then raise exception 'Unknown action'; end if;
  perform pg_advisory_xact_lock(hashtext('shelf:property:' || coalesce(p_id::text, '')));
  select * into p from public.properties where id = p_id for update;
  if not found then raise exception 'Property not found'; end if;
  select * into s from public.record_shelf where kind = 'property' and record_id = p_id;
  if p_action = 'remove' then
    if s.state = 'removed' then return jsonb_build_object('id', p_id, 'state', 'removed', 'appraisals', 0); end if;
    why := public.property_remove_block(p_id);
    if why <> '' then raise exception '%', why; end if;
    went := public.property_goes_with(p_id)->'goes';   -- 096: said again in Removed
    -- its appraisal drafts come off with it (none is sent, or the file would be kept); one already in Removed keeps its own clock
    with moved as (
      insert into public.record_shelf (kind, record_id, state, at, by, label, kept)
      select 'appraisal', v.id, 'removed', now(), me, public.appraisal_shelf_label(v.address, v.title),
             jsonb_build_object('with_property', p_id, 'archived', coalesce(x.state = 'archived', false))
        from public.appraisal_views v left join public.record_shelf x on x.kind = 'appraisal' and x.record_id = v.id
       where v.property_id = p_id and x.state is distinct from 'removed'
      on conflict (kind, record_id) do update set state = 'removed', at = now(), by = excluded.by, label = excluded.label, kept = excluded.kept
      returning record_id)
    select count(*) into n from moved;
    insert into public.record_shelf (kind, record_id, state, by, label, kept)
      values ('property', p_id, 'removed', me, left(coalesce(nullif(btrim(p.address), ''), 'No address yet'), 400), jsonb_build_object('address', p.address, 'went', went));   -- 096: went
    -- the address is released, so the same address can be started again as a new file; it is kept above and goes back on restore
    update public.properties set address = '' where id = p_id;
    return jsonb_build_object('id', p_id, 'state', 'removed', 'appraisals', n);
  end if;
  if s.state is distinct from 'removed' then raise exception 'This file isn''t in Removed'; end if;
  if s.kept ? 'joined_to' then raise exception 'This file was joined to %, so it stays in Removed', coalesce((select nullif(btrim(o.address), '') from public.properties o where o.id = (s.kept->>'joined_to')::uuid), 'another one'); end if;   -- 097
  if s.at < now() - interval '30 days' then raise exception 'It has been more than 30 days, so this file can no longer be brought back here'; end if;
  addr := coalesce(s.kept->>'address', '');
  -- the same address written exactly, or as agent_appraisal_create would match it ("Rd" for "Road")
  select o.address into other from public.properties o where o.id <> p_id and btrim(o.address) <> ''
     and (lower(trim(regexp_replace(o.address, '\s+', ' ', 'g'))) = lower(trim(regexp_replace(addr, '\s+', ' ', 'g'))) or public.appraisal_addr_same(o.address, addr))
   order by o.created_at limit 1;
  if length(btrim(addr)) >= 3 and other is not null then
    raise exception 'Another property file now has this address (%). Use that file, or remove it first', btrim(other);
  end if;
  delete from public.record_shelf where kind = 'property' and record_id = p_id;   -- off the shelf first, so its address can go back
  update public.properties set address = addr where id = p_id;
  -- the appraisal drafts that came off with it come back, as they were (an archived one to Archived)
  update public.record_shelf set state = 'archived', at = now(), by = me, kept = '{}'::jsonb
   where kind = 'appraisal' and state = 'removed' and kept->>'with_property' = p_id::text and coalesce((kept->>'archived')::boolean, false);
  with back as (delete from public.record_shelf where kind = 'appraisal' and state = 'removed' and kept->>'with_property' = p_id::text returning record_id)
  select count(*) into n from back;
  return jsonb_build_object('id', p_id, 'state', null, 'appraisals', n);
end $$;

-- ───── holding both records, without waiting ─────
-- Every row the one that goes is named on, the row it hangs off, both records, and the names the portal's own matching locks (an email in
-- person_find, a file on its shelf, an address in lead_property_for). Tim's taps lock these in other orders, so nothing here ever waits: it lets
-- go of everything, waits a moment and tries again (061, 068, 069), then says "Busy, try again".
create function public.double_take(p_kind text, p_keep uuid, p_go uuid) returns void
language plpgsql security definer set search_path = public as $$
declare r record; k text;
begin
  for i in 1 .. 8 loop
    begin
      for k in
        select 'lw0-person:' || q.value_norm from public.crm_contact_methods q where p_kind = 'person' and q.contact_id in (p_keep, p_go) and q.kind = 'email' and coalesce(q.value_norm, '') <> ''
        union select 'shelf:property:' || q.id from public.properties q where p_kind = 'home' and q.id in (p_keep, p_go)
        union select 'buyers:' || q.id from public.properties q where p_kind = 'home' and q.id in (p_keep, p_go)   -- 085: a plan being saved finishes first
        union select 'lw1-address:' || lower(public.lead_addr(q.address)) from public.properties q where p_kind = 'home' and q.id in (p_keep, p_go) order by 1
      loop
        if not pg_try_advisory_xact_lock(hashtext(k)) then raise exception using errcode = 'lock_not_available', message = 'Being used'; end if;
      end loop;
      execute format('select 1 from %s t where t.id in ($1, $2) order by t.id for update nowait', public.double_table(p_kind)) using p_keep, p_go;
      for r in select split_part(n.col, '.', 1) t, split_part(n.col, '.', 2) f from public.double_known(p_kind) n where n.col !~ '^(doubles_told_apart|record_shelf)\.' order by n.col loop
        execute format('select 1 from public.%I t where t.%I in ($1, $2) for no key update nowait', r.t, r.f) using p_keep, p_go;
      end loop;
      if p_kind = 'person' then
        perform 1 from public.leads l where l.id in (select x.lead_id from public.lead_people x where x.contact_id in (p_keep, p_go)) for no key update nowait;
        perform 1 from public.lead_people x where x.lead_id in (select y.lead_id from public.lead_people y where y.contact_id = p_go) for no key update nowait;
        perform 1 from public.agreements g where g.id in (select x.agreement_id from public.agreement_people x where x.contact_id = p_go) for no key update nowait;
      elsif p_kind = 'home' then
        perform 1 from public.agreement_people x where x.agreement_id in (select g.id from public.agreements g where g.property_id = p_go) for no key update nowait;
      end if;
      exit;
    exception when lock_not_available then
      if i = 8 then raise exception 'Busy, try again'; end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
end $$;
revoke all on function public.double_take(text, uuid, uuid) from public, anon, authenticated;

-- read again once both are held: null when it can go ahead, or what to send back to the page (nothing has changed then)
create function public.double_ready(p_kind text, p_keep uuid, p_go uuid, p_seen text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare g jsonb; k jsonb;
begin
  g := public.agent_double_get(p_kind, p_keep, p_go);
  if g->>'state' = 'gone' then return g; end if;
  k := (case when g->'a'->>'id' = p_keep::text then g->'a' else g->'b' end)->'keep';
  if g->>'seen' is distinct from p_seen or g->>'stop' <> '' or k->>'ok' is distinct from 'true' then return jsonb_build_object('state', 'changed', 'now', g); end if;
  return null;
end $$;
revoke all on function public.double_ready(text, uuid, uuid, text) from public, anon, authenticated;

-- ───── people ─────
create function public.agent_person_double_join(p_keep uuid, p_go uuid, p_seen text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare back jsonb; k public.crm_contacts; g public.crm_contacts; kept jsonb; moved jsonb; words text; l public.person_links; ld uuid; i int := 0; r record; best text; me text := left(coalesce(auth.jwt()->>'email', 'agent'), 254);
  places jsonb; dt text := to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY');
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_keep is null or p_go is null or p_keep = p_go then raise exception 'Choose the one to keep'; end if;
  perform pg_advisory_xact_lock(hashtext('person-same'));   -- 083: one join of people at a time, taken before any row
  perform public.double_take('person', p_keep, p_go);
  back := public.double_ready('person', p_keep, p_go, p_seen); if back is not null then return back; end if;
  select * into k from public.crm_contacts where id = p_keep; select * into g from public.crm_contacts where id = p_go;
  -- what moves, and the kept record as it was: kept on the one that goes, enough to put it back by hand
  moved := public.double_moving('person', p_go);
  kept := jsonb_build_object('record', to_jsonb(k) - 'custom' - 'external_ids',
    'methods', (select jsonb_agg(to_jsonb(x)) from public.crm_contact_methods x where x.contact_id = p_keep), 'places', (select jsonb_agg(to_jsonb(x)) from public.crm_property_links x where x.contact_id = p_keep),
    'tags', (select jsonb_agg(x.tag_id) from public.crm_contact_tags x where x.contact_id = p_keep),
    'shared_goals', (select jsonb_agg(to_jsonb(x)) from public.lead_people x where x.contact_id = p_keep and x.lead_id in (select y.lead_id from public.lead_people y where y.contact_id = p_go)),
    'their_places', (select jsonb_agg(to_jsonb(x)) from public.crm_property_links x where x.contact_id = p_go));
  words := public.person_join_words(p_go, p_keep);
  -- where each of them is linked now: a link the kept person's own file ended is never started again by the other record's lead
  select coalesce(jsonb_agg(jsonb_build_object('p', x.property_id, 'r', x.role, 'on', case when y.id is null then x.is_current when y.is_current then true else x.is_current and (coalesce(x.source, '') not in ('lead', 'relab_tim') or coalesce(y.source, '') in ('lead', 'relab_tim')) end,
      'started', least(x.started_on, y.started_on), 'ended', case when y.id is null then x.ended_on else y.ended_on end, 'notes', coalesce(nullif(y.notes, ''), x.notes), 'source', coalesce(y.source, x.source))), '[]'::jsonb) into places
    from public.crm_property_links x left join public.crm_property_links y on y.contact_id = p_keep and y.property_id = x.property_id and y.role = x.role where x.contact_id = p_go;

  -- the ways to reach them, with an opt-out or a bounce on either staying on
  insert into public.crm_contact_methods as t (contact_id, kind, label, value, value_norm, is_primary, opted_out_at, bounced_at, source, got, found_where, found_on)
    select p_keep, x.kind, x.label, x.value, x.value_norm, false, x.opted_out_at, x.bounced_at, x.source, x.got, x.found_where, x.found_on from public.crm_contact_methods x where x.contact_id = p_go
    on conflict (contact_id, kind, value_norm) do update set opted_out_at = coalesce(t.opted_out_at, excluded.opted_out_at), bounced_at = coalesce(t.bounced_at, excluded.bounced_at) where (t.opted_out_at is null and excluded.opted_out_at is not null) or (t.bounced_at is null and excluded.bounced_at is not null);
  -- the same email, noticed on one and given on the other: given
  update public.crm_contact_methods t set got = x.got from public.crm_contact_methods x where t.contact_id = p_keep and x.contact_id = p_go and t.kind = 'email' and x.kind = 'email' and t.value_norm = x.value_norm and t.got = 'found' and x.got is distinct from 'found';
  update public.crm_contact_methods t set opted_out_at = (select min(z.opted_out_at) from public.crm_contact_methods z where z.contact_id in (p_keep, p_go) and z.value_norm = t.value_norm and z.kind in ('mobile', 'phone'))   -- a mobile kept as a phone is one number
   where t.contact_id = p_keep and t.kind in ('mobile', 'phone') and t.opted_out_at is null and exists (select 1 from public.crm_contact_methods z where z.contact_id in (p_keep, p_go) and z.value_norm = t.value_norm and z.kind in ('mobile', 'phone') and z.opted_out_at is not null);
  update public.crm_contact_methods t set is_primary = true where t.id in (select distinct on (case when x.kind in ('mobile', 'phone') then 'phone' else x.kind end) x.id from public.crm_contact_methods x where x.contact_id = p_keep
     and not exists (select 1 from public.crm_contact_methods z where z.contact_id = p_keep and z.is_primary and (z.kind = x.kind or (z.kind in ('mobile', 'phone') and x.kind in ('mobile', 'phone'))))
     and x.kind in ('email', 'mobile', 'phone') order by case when x.kind in ('mobile', 'phone') then 'phone' else x.kind end, x.created_at, x.id);

  -- blanks on the kept record are filled; what differs goes to the notes. The higher of the two standings stays, or a goal already connected would
  -- read as not; an opt-out, "do not contact" or a death on either stays
  best := case when array_position(array['lead', 'contact', 'customer', 'client'], g.relationship) > array_position(array['lead', 'contact', 'customer', 'client'], k.relationship) then g.relationship else k.relationship end;
  update public.crm_contacts set
    display_name = coalesce(nullif(btrim(k.display_name), ''), g.display_name, ''), first_name = coalesce(nullif(btrim(k.first_name), ''), g.first_name), last_name = coalesce(nullif(btrim(k.last_name), ''), g.last_name),
    preferred_name = coalesce(nullif(btrim(k.preferred_name), ''), g.preferred_name), legal_name = coalesce(nullif(btrim(k.legal_name), ''), g.legal_name), salutation = coalesce(nullif(btrim(k.salutation), ''), g.salutation),
    organisation_name = coalesce(nullif(btrim(k.organisation_name), ''), g.organisation_name), lead_source = coalesce(nullif(btrim(k.lead_source), ''), g.lead_source), primary_agent_email = coalesce(nullif(btrim(k.primary_agent_email), ''), g.primary_agent_email),
    summary = coalesce(nullif(btrim(k.summary), ''), g.summary), lockedon_client_id = coalesce(nullif(btrim(k.lockedon_client_id), ''), g.lockedon_client_id),
    how_met = coalesce(k.how_met, g.how_met), met_on = case when k.how_met is null then g.met_on else k.met_on end, how_met_note = case when k.how_met is null then g.how_met_note else k.how_met_note end,
    last_contacted_at = greatest(k.last_contacted_at, g.last_contacted_at), contact_since = least(k.contact_since, g.contact_since), relationship = best,
    status = case when 'deceased' in (g.status, k.status) then 'deceased' when 'do_not_contact' in (g.status, k.status) then 'do_not_contact' else k.status end,
    external_ids = coalesce(g.external_ids, '{}'::jsonb) || coalesce(k.external_ids, '{}'::jsonb),
    notes = case when words = '' then k.notes else concat_ws(E'\n', nullif(k.notes, ''), 'From the record joined on ' || dt || ': ' || rtrim(words, '. ') || '.') end
   where id = p_keep;

  -- their no to emails, by 083's one rule: a no on the record that goes, or on an address of theirs, wins over a yes here, with its line in the history
  perform public.person_carry_no(p_go, p_keep);

  -- everything of theirs that isn't one goal's (063's own lines)
  -- 086: "Not sent after all" puts back the last contact before that send. With two people's reports now one person's, each send remembers the
  -- latest real contact before it: never another send, which could be taken back too
  for i in 1 .. 50 loop
    update public.area_reports x set sent_prev = y.sent_prev from public.area_reports y
     where x.contact_id in (p_go, p_keep) and y.contact_id in (p_go, p_keep) and y.sent_at = x.sent_prev and y.sent_at < x.sent_at and y.sent_prev is distinct from x.sent_prev;
    exit when not found;
  end loop;
  update public.area_reports x set sent_prev = greatest(x.sent_prev, (select max(v.at) from (select k.last_contacted_at union all select g.last_contacted_at
      union all select z.sent_prev from public.area_reports z where z.contact_id in (p_go, p_keep)) v(at)
     where v.at < x.sent_at and not exists (select 1 from public.area_reports y where y.contact_id in (p_go, p_keep) and y.sent_at = v.at)))
   where x.contact_id in (p_go, p_keep) and x.sent_at is not null;
  perform public.person_join_rest(null, p_go, p_keep);
  -- each row in the portal that is them, by the "Same person?" answer itself; a question about somebody else is asked again
  loop
    i := i + 1; if i > 2000 then raise exception 'Too much on this record to join'; end if;
    select * into l from public.person_links where contact_id = p_go order by case when source in ('lead', 'lead_person') then 1 else 0 end, created_at, id limit 1; exit when not found;
    update public.person_links set doubt = coalesce(doubt, 'Joined by Tim'), doubt_contact_id = p_keep where id = l.id;
    perform public.agent_person_link_resolve(l.id, true);
    if l.doubt is not null and (l.doubt_contact_id <> p_keep or l.doubt like 'This name looks like more than one person%') then   -- 083: one that asks him to split a name stays
      update public.person_links set matched_by = l.matched_by, doubt = l.doubt, doubt_contact_id = nullif(l.doubt_contact_id, p_keep), resolved_at = null, resolved_by = null where id = l.id and contact_id = p_keep; end if;
  end loop;
  -- a goal that names them with no such row
  for ld in select x.lead_id from public.lead_people x where x.contact_id = p_go union select x.id from public.leads x where x.contact_id = p_go loop perform public.lead_person_join(ld, p_go, p_keep); end loop;
  for ld in select x.id from public.leads x where x.contact_id = p_keep loop perform public.lead_stamp_connected(ld); end loop;
  -- a question that named the one that went: about the two of them it is answered (one that lead_person_join moved here with its goal names the one kept); about anyone else it now names the one kept
  update public.person_links set matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = me, updated_at = now() where contact_id = p_keep and doubt_contact_id in (p_go, p_keep) and doubt not like 'This name looks like more than one person%';
  update public.person_links set doubt_contact_id = null, updated_at = now() where contact_id = p_keep and doubt_contact_id in (p_go, p_keep);   -- 083: the one that asks him to split a name, asking about nobody else
  update public.person_links set doubt_contact_id = p_keep, updated_at = now() where doubt_contact_id = p_go;
  -- the rest of the list in double_known
  update public.first_visit_people x set contact_id = p_keep where x.contact_id = p_go and not exists (select 1 from public.first_visit_people y where y.first_visit_id = x.first_visit_id and y.contact_id = p_keep);
  update public.property_people set contact_id = p_keep where contact_id = p_go;
  update public.agreement_people x set contact_id = p_keep where x.contact_id = p_go and x.signed_at is null and exists (select 1 from public.agreements a where a.id = x.agreement_id and a.status = 'draft');
  update public.qa_answers set contact_id = p_keep where contact_id = p_go;
  update public.ql_listings set vendor_contact_id = p_keep where vendor_contact_id = p_go;
  update public.report_signups set contact_id = p_keep where contact_id = p_go;
  -- the places, once, as worked out above; theirs then end
  for r in select x.* from jsonb_to_recordset(places) x(p uuid, r text, "on" boolean, started date, ended date, notes text, source text) loop
    insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, notes, source) values (p_keep, r.p, r.r, r."on", r.started, case when r."on" then null else coalesce(r.ended, current_date) end, r.notes, r.source)
    on conflict (contact_id, property_id, role) do update set is_current = excluded.is_current, started_on = excluded.started_on, ended_on = excluded.ended_on, notes = excluded.notes;
  end loop;
  update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = p_go and is_current;
  -- archived, saying which it joined (archived_by empty is how 061 knows a joined record, and never brings one back)
  update public.crm_contacts set archived_at = coalesce(archived_at, now()), status = 'archived', archived_by = null,
    notes = case when archived_at is null then concat_ws(E'\n', nullif(notes, ''), 'Joined to another record by Tim on ' || dt) else notes end,
    custom = coalesce(custom, '{}'::jsonb) || jsonb_build_object('joined_to', p_keep, 'joined', jsonb_build_object('to', p_keep, 'at', now(), 'by', me, 'status', g.status, 'moved', moved, 'kept_before', kept))
   where id = p_go;
  return jsonb_build_object('state', 'joined', 'id', p_keep, 'name', public.person_shown(p_keep));
exception when lock_not_available or deadlock_detected then raise exception 'Busy, try again';
end $$;
revoke all on function public.agent_person_double_join(uuid, uuid, text) from public, anon;
grant execute on function public.agent_person_double_join(uuid, uuid, text) to authenticated;

-- ───── homes ─────
create function public.agent_home_double_join(p_keep uuid, p_go uuid, p_seen text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare back jsonb; kp public.properties; gp public.properties; moved jsonb; formal boolean; r record; pin jsonb; lk uuid; n int; k0 text; k1 text; me text := left(coalesce(auth.jwt()->>'email', 'agent'), 254); held boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_keep is null or p_go is null or p_keep = p_go then raise exception 'Choose the one to keep'; end if;
  perform public.double_take('home', p_keep, p_go);
  back := public.double_ready('home', p_keep, p_go, p_seen); if back is not null then return back; end if;
  select * into kp from public.properties where id = p_keep; select * into gp from public.properties where id = p_go;
  formal := public.property_remove_block(p_keep) <> '';
  moved := public.double_moving('home', p_go);
  held := public.home_holds(p_keep, 'appointment');   -- read once, before anything moves
  -- photos and documents Tim filed (a signed one would have stopped the join): the row moves, the file stays where it is
  perform set_config('app.home_join', 'on', true);
  update public.property_documents set property_id = p_keep where property_id = p_go;
  perform set_config('app.home_join', 'off', true);
  -- drafts
  update public.appraisal_views set property_id = p_keep where property_id = p_go and status <> 'sent';
  update public.record_shelf set kept = kept - 'with_property' where kind = 'appraisal' and record_id in (select v.id from public.appraisal_views v where v.property_id = p_keep) and kept->>'with_property' = p_go::text;
  if not held and public.home_appointment_off(p_keep, p_go) = '' then update public.prelistings set property_id = p_keep where property_id = p_go; end if;
  -- people not already on the one kept, and never one taken off a file. Each row's link to its person is held still while the file changes (072)
  select coalesce(max(x.position), 0) into n from public.property_people x where x.property_id = p_keep;
  for r in select x.id, x.role from public.property_people x where x.property_id = p_go and x.role <> 'former' and not public.home_person_there(p_keep, x.id) order by x.position, x.id loop
    n := n + 1; select x.id into lk from public.person_links x where x.source = 'property_people' and x.source_id = r.id;
    pin := public.contact_pin(lk);
    update public.property_people set property_id = p_keep, position = n, role = case when formal then 'contact' else r.role end where id = r.id;
    perform public.contact_unpin(pin, (select x.contact_id from public.person_links x where x.id = lk));
  end loop;
  update public.person_links x set property_id = p_keep, updated_at = now() where x.property_id = p_go
     and not (x.source = 'property_people' and exists (select 1 from public.property_people y where y.id = x.source_id and y.property_id = p_go))
     and not (x.source = 'prelisting' and exists (select 1 from public.prelistings y where y.id = x.source_id and y.property_id = p_go))
     and not (x.source = 'agreement_people' and exists (select 1 from public.agreement_people y join public.agreements a on a.id = y.agreement_id where y.id = x.source_id and a.property_id = p_go));
  -- who owns it, and was: copied where the home kept doesn't have that person in that part already, then ended on the one that goes
  insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, notes, source)
    select x.contact_id, p_keep, x.role, x.is_current, x.started_on, x.ended_on, x.notes, x.source from public.crm_property_links x where x.property_id = p_go on conflict (contact_id, property_id, role) do nothing;
  update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where property_id = p_go and is_current;
  -- goals, steps, calls and visits, what people want, and answers Tim filled in
  update public.leads set property_id = p_keep, place = left(btrim(kp.address), 300), became_file_at = case when not kp.profile_only and became_file_at is null and status = 'open' then now() else became_file_at end where property_id = p_go;
  update public.crm_tasks set property_id = p_keep where property_id = p_go;
  update public.crm_communication_links x set property_id = p_keep where x.property_id = p_go
     and not exists (select 1 from public.crm_communication_links y where y.communication_id = x.communication_id and y.property_id = p_keep and y.contact_id is not distinct from x.contact_id and y.role = x.role);
  update public.crm_profiles set property_id = p_keep where property_id = p_go;
  update public.qa_answers x set property_id = p_keep, source_ref = case when x.source_ref = p_go then p_keep else x.source_ref end where x.property_id = p_go and not exists (select 1 from public.qa_answers y where y.property_id = p_keep and y.question_key = x.question_key and y.contact_id is not distinct from x.contact_id)
     and (x.question_key <> 'wd_in_mind' or x.by_vendor or x.id in (select (public.buyers_words_row(p_go, q.who)).id from (select null::uuid who union all select y.id from public.property_people y where y.property_id in (p_go, p_keep) and y.role <> 'former') q))
     and not (x.source_ref = p_go and exists (select 1 from public.qa_answers y where y.question_key = x.question_key and y.source = x.source and y.source_ref = p_keep));   -- 085: the words its page shows, not older ones beneath them, nor a second answer kept under the home itself
  -- 085 finds who they had in mind through the person or the visit it was written under. Where that stays on the file that goes, it is kept
  -- under the same person on the home kept, else under the home itself; if there are words there already, it stays with its file
  for r in select a.id, vp.first_visit_id fv, g.id gid, g.property_id gp, g.contact_id gc, btrim(g.email) ge, public.norm_name(g.legal_name) gn from public.qa_answers a
             left join public.first_visit_people vp on vp.id = a.source_ref left join public.property_people g on g.id = coalesce(vp.property_person_id, a.source_ref)
            where a.property_id = p_keep and a.question_key = 'wd_in_mind' and not a.by_vendor
              and (g.property_id = p_go or exists (select 1 from public.first_visits f where f.property_id = p_go and f.id in (vp.first_visit_id, a.source_ref))) order by a.answered_at desc, a.id loop
    lk := case when r.gp = p_keep then r.gid else (select k.id from public.property_people k where k.property_id = p_keep and k.role <> 'former' and ((r.gc is not null and k.contact_id = r.gc) or (r.ge <> '' and lower(btrim(k.email)) = lower(r.ge))
       or (r.gn <> '' and public.norm_name(k.legal_name) = r.gn and (r.ge = '' or btrim(k.email) = ''))) order by k.position, k.id limit 1) end;
    if (public.buyers_words_row(p_keep, lk)).id is not null then
      update public.qa_answers set property_id = p_go where id = r.id;
    else
      -- older words on the file that goes may still hold that place (an earlier join left them): they stay there without it
      update public.qa_answers y set source_ref = null from public.qa_answers a where a.id = r.id and y.id <> r.id and y.question_key = a.question_key and y.source = a.source and y.source_ref = coalesce(lk, p_keep) and y.property_id is distinct from p_keep;
      update public.qa_answers set source_ref = coalesce(lk, p_keep) where id = r.id;
    end if;
  end loop;
  -- area reports, as a save that points one at another home does it (086): what it gave the other profile is forgotten, so it only ever fills a blank here
  update public.area_reports set property_id = p_keep, gave = '{}'::jsonb where property_id = p_go;
  -- notes about the home are kept by address: under the kept home's own when it has a whole one
  k0 := public.sales_prop_key(gp.address); k1 := public.sales_prop_key(kp.address);
  if k0 is not null and k1 is not null and k0 <> k1 and not exists (select 1 from public.properties o where o.id <> p_go and public.sales_prop_key(o.address) = k0) then update public.property_notes set prop_key = k1 where prop_key = k0; end if;
  -- a goal's place that isn't a file yet is made one first (059 keeps a goal's place off the shelf); then Removed, by the one way there is
  if gp.profile_only then update public.properties set profile_only = false where id = p_go; end if;
  perform public.agent_property_shelve(p_go, 'remove');
  -- the Diary's pointer, when its migration is there: a note written with no signal for the home that went lands on the one kept
  if exists (select 1 from pg_attribute a where a.attrelid = 'public.properties'::regclass and a.attname = 'replaced_by' and not a.attisdropped) then
    execute 'update public.properties set replaced_by = null where id = $1 and replaced_by = $2' using p_keep, p_go;
    execute 'update public.properties set replaced_by = $1 where id = $2 or replaced_by = $2' using p_keep, p_go;   -- and one that went before follows on, so there is never a chain
  end if;
  update public.record_shelf set kept = kept || jsonb_build_object('joined_to', p_keep, 'joined_address', btrim(kp.address), 'joined', jsonb_build_object('to', p_keep, 'at', now(), 'by', me, 'profile_only', gp.profile_only, 'notes_key', k0, 'moved', moved)) where kind = 'property' and record_id = p_go;
  return jsonb_build_object('state', 'joined', 'id', p_keep, 'name', btrim(kp.address));
exception when lock_not_available or deadlock_detected then raise exception 'Busy, try again';
end $$;
revoke all on function public.agent_home_double_join(uuid, uuid, text) from public, anon;
grant execute on function public.agent_home_double_join(uuid, uuid, text) to authenticated;

-- ───── goals ─────
create function public.agent_goal_double_join(p_keep uuid, p_go uuid, p_seen text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare back jsonb; k public.leads; g public.leads; moved jsonb; o text[] := '{}'; t public.crm_tasks; w public.crm_profiles; nt text; dt text := to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY'); me text := left(coalesce(auth.jwt()->>'email', 'agent'), 254);
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_keep is null or p_go is null or p_keep = p_go then raise exception 'Choose the one to keep'; end if;
  perform public.double_take('goal', p_keep, p_go);
  back := public.double_ready('goal', p_keep, p_go, p_seen); if back is not null then return back; end if;
  select * into k from public.leads where id = p_keep; select * into g from public.leads where id = p_go;
  moved := public.double_moving('goal', p_go);
  -- one open step to a goal (069's reminders count as one): the kept goal's stays, and the other's goes into the notes
  if exists (select 1 from public.crm_tasks x where x.lead_id = p_keep and x.done_at is null) then
    select * into t from public.crm_tasks x where x.lead_id = p_go and x.done_at is null;
    if found then
      if coalesce(t.source, '') not like 'report\_trail:%' then o := o || ('next step ' || rtrim(btrim(t.title), '. ') || coalesce(', due ' || public.contact_day((t.due_at at time zone 'Pacific/Auckland')::date), '') || coalesce(' (' || nullif(btrim(t.notes), '') || ')', '')); end if;
      update public.crm_tasks set lead_id = p_keep where lead_id = p_go and done_at is not null;
    else update public.crm_tasks set lead_id = p_keep where lead_id = p_go; end if;
  else update public.crm_tasks set lead_id = p_keep where lead_id = p_go; end if;
  -- people not already on it, never as the one to connect with first (that is the person both goals are for)
  update public.lead_people x set lead_id = p_keep, connect_first = false where x.lead_id = p_go and not exists (select 1 from public.lead_people y where y.lead_id = p_keep and y.contact_id = x.contact_id);
  update public.crm_communication_links set lead_id = p_keep where lead_id = p_go;
  update public.property_notes set lead_id = p_keep where lead_id = p_go;
  update public.report_signups set lead_id = p_keep where lead_id = p_go;
  update public.area_reports set lead_id = p_keep where lead_id = p_go;
  select * into w from public.crm_profiles x where x.lead_id = p_go;
  if found then
    if not exists (select 1 from public.crm_profiles x where x.lead_id = p_keep) then update public.crm_profiles set lead_id = p_keep where id = w.id;
    elsif public.want_words(w) <> '' then o := o || ('what they want: ' || public.want_words(w)); end if;
  end if;
  -- blanks on the kept goal are filled; what differs goes into its notes under a dated line
  if btrim(g.said) <> '' and btrim(k.said) <> '' and public.norm_name(g.said) <> public.norm_name(k.said) then o := o || ('what was said: ' || btrim(g.said)); end if;
  if btrim(g.came_from) <> '' and btrim(k.came_from) <> '' and public.norm_name(g.came_from) <> public.norm_name(k.came_from) then o := o || ('came from ' || btrim(g.came_from)); end if;
  if btrim(g.link) <> '' and btrim(k.link) <> '' and g.link <> k.link then o := o || ('link ' || btrim(g.link)); end if;
  if g.told_by_contact_id is not null and k.told_by_contact_id is not null and g.told_by_contact_id <> k.told_by_contact_id then o := o || ('told by ' || public.person_shown(g.told_by_contact_id));
  elsif btrim(g.told_by) <> '' and btrim(k.told_by) <> '' and public.norm_name(g.told_by) <> public.norm_name(k.told_by) then o := o || ('told by ' || btrim(g.told_by)); end if;
  if btrim(g.notes) <> '' then o := o || ('its notes: ' || btrim(g.notes)); end if;
  nt := btrim(k.notes); if array_length(o, 1) > 0 then nt := concat_ws(E'\n', nullif(nt, ''), 'From the goal joined on ' || dt || ', ' || rtrim(array_to_string(o, '; '), '. ') || '.'); end if;
  if length(nt) > 20000 then raise exception 'The notes on these two are too long to go together. Shorten one first'; end if;
  update public.leads set notes = nt, said = case when btrim(k.said) = '' then g.said else k.said end, came_from = case when btrim(k.came_from) = '' then g.came_from else k.came_from end,
    link = case when btrim(k.link) = '' then g.link else k.link end, told_by = case when btrim(k.told_by) = '' and k.told_by_contact_id is null then g.told_by else k.told_by end,
    told_by_contact_id = case when btrim(k.told_by) = '' or k.told_by_contact_id is not null then coalesce(k.told_by_contact_id, g.told_by_contact_id) else null end,
    place = case when btrim(k.place) = '' then g.place else k.place end, card_doc_id = coalesce(k.card_doc_id, g.card_doc_id),
    lockedon_added_at = least(k.lockedon_added_at, g.lockedon_added_at), became_file_at = least(k.became_file_at, g.became_file_at) where id = p_keep;
  perform public.lead_stamp_connected(p_keep);
  perform public.area_report_mark(p_keep); perform public.area_report_mark(p_go);   -- 086: "Prospective seller" goes with the reports
  update public.leads set status = 'closed', closed_at = now(), closed_reason = 'joined', closed_note = 'Joined to the goal you kept, on ' || dt,
    joined = jsonb_build_object('to', p_keep, 'at', now(), 'by', me, 'moved', moved, 'kept_before', to_jsonb(k)) where id = p_go;
  return jsonb_build_object('state', 'joined', 'id', p_keep, 'name', public.person_shown(k.contact_id));
exception when lock_not_available or deadlock_detected then raise exception 'Busy, try again';
end $$;
revoke all on function public.agent_goal_double_join(uuid, uuid, text) from public, anon;
grant execute on function public.agent_goal_double_join(uuid, uuid, text) to authenticated;
  n := n + 1; if not coalesce(((select md5(string_agg(pg_get_triggerdef(t.oid), '|' order by c.relname, t.tgname)) from pg_trigger t join pg_class c on c.oid = t.tgrelid where c.relnamespace = 'public'::regnamespace and not t.tgisinternal) = guards), false) then bad := bad || 'a guard changed; '; end if;

  -- ═══ every foreign key is on the list, and the list names only what is there ═══
  for r in select e.kind, c.relname || '.' || a.attname col from (values ('person'), ('home'), ('goal')) e(kind) join pg_constraint o on o.contype = 'f' and o.confrelid = public.double_table(e.kind) join pg_class c on c.oid = o.conrelid
      join pg_attribute a on a.attrelid = c.oid and a.attnum = any (o.conkey) where not exists (select 1 from public.double_known(e.kind) d where d.col = c.relname || '.' || a.attname) and c.relname || '.' || a.attname <> 'properties.replaced_by' loop
    n := n + 1; bad := bad || 'not on the list for a ' || r.kind || ': ' || r.col || '; '; end loop;
  select count(*) into k from (values ('person'), ('home'), ('goal')) e(kind), public.double_known(e.kind) d where not exists (select 1 from pg_attribute a join pg_class c on c.oid = a.attrelid where c.relnamespace = 'public'::regnamespace and c.relname || '.' || a.attname = d.col and not a.attisdropped);
  n := n + 1; if not coalesce((k = 0), false) then bad := bad || 'the list names a column that is not there; '; end if;
  n := n + 1; if not coalesce(((select bool_and(d.does in ('moves', 'stays', 'stops') and d.note <> '') from (values ('person'), ('home'), ('goal')) e(kind), public.double_known(e.kind) d)), false) then bad := bad || 'each line says what happens; '; end if;
  n := n + 1; if not coalesce((not exists (select 1 from public.crm_contacts c where public.double_strangers('person', c.id) <> '') and not exists (select 1 from public.properties p where public.double_strangers('home', p.id) <> '')
    and not exists (select 1 from public.leads l where public.double_strangers('goal', l.id) <> '')), false) then bad := bad || 'a record already there is used by a column not on the list; '; end if;

  -- ═══ people: what counts as a possible double ═══
  insert into public.properties (address) values ('1 Rbdb Street, Rbton') returning id into h1;
  insert into public.properties (address) values ('2 Rbdb Street, Rbton') returning id into h2;
  insert into public.properties (address) values ('3 Rbdb Street, Rbton') returning id into h3;
  insert into public.crm_contacts (display_name, first_name, relationship, notes, marketing_consent) values ('Sam Rbdb', 'Sam', 'lead', 'Kept note.', 'unknown') returning id into ka;
  insert into public.crm_contacts (display_name, legal_name, relationship, notes, marketing_consent, consent_source, how_met, temperature) values ('Sam Rbdb-Test', 'Samuel Rbdb', 'contact', 'Likes the sun.', 'opted_out', 'Said so by phone', 'open_home', 'timeframe') returning id into go;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values (ka, 'mobile', '021 000 0101', true, 'lead'), (ka, 'email', 'rb-db-a@example.com', true, 'lead'), (go, 'phone', '021 0000101', true, 'lead'), (go, 'email', 'rb-db-b@example.com', true, 'lead');
  update public.crm_contact_methods set opted_out_at = now() where contact_id = go and kind = 'phone';
  n := n + 1; if not coalesce(((select d.why from public.doubles_pairs() d where d.kind = 'person' and d.a = least(ka, go) and d.b = greatest(ka, go)) = 'Same phone number'), false) then bad := bad || 'the same mobile, one kept as a phone; '; end if;
  insert into public.crm_contacts (display_name) values ('Robin Rbdb') returning id into c3; insert into public.crm_contacts (display_name) values ('Robin  RBDB') returning id into c4;
  insert into public.crm_contacts (display_name) values ('Robin') returning id into u;
  n := n + 1; if not coalesce((public.person_join_words(u, c3) = '' and public.person_join_words(c3, u) = 'saved as Robin Rbdb'), false) then bad := bad || 'a name already inside the one kept is no difference, and a fuller one is: ' || coalesce((public.person_join_words(c3, u))::text, '') || '; '; end if;
  delete from public.crm_contacts where id = u; u := null;
  n := n + 1; if not coalesce((not exists (select 1 from public.doubles_pairs() d where c3 in (d.a, d.b))), false) then bad := bad || 'the same name alone is not a double; '; end if;
  insert into public.crm_property_links (contact_id, property_id, role) values (c3, h3, 'owner'), (c4, h3, 'owner');
  n := n + 1; if not coalesce(((select d.why from public.doubles_pairs() d where d.kind = 'person' and c3 in (d.a, d.b)) = 'Same name, same home'), false) then bad := bad || 'the same full name at the same home; '; end if;
  update public.crm_contacts set display_name = 'Robin' where id in (c3, c4);
  n := n + 1; if not coalesce((not exists (select 1 from public.doubles_pairs() d where c3 in (d.a, d.b))), false) then bad := bad || 'a first name alone is not a full name; '; end if;
  update public.crm_contacts set display_name = 'Robin Rbdb' where id in (c3, c4);
  update public.crm_contacts set archived_at = now(), status = 'archived', archived_by = 'rb' where id = c4;
  n := n + 1; if not coalesce((not exists (select 1 from public.doubles_pairs() d where c3 in (d.a, d.b))), false) then bad := bad || 'an archived person is not a double; '; end if;
  update public.crm_contacts set archived_at = null, status = 'active', archived_by = null, kind = 'company' where id = c4;
  n := n + 1; if not coalesce((not exists (select 1 from public.doubles_pairs() d where c3 in (d.a, d.b))), false) then bad := bad || 'a company is not a double of a person; '; end if;
  update public.crm_contacts set kind = 'person' where id = c4;

  -- ═══ Not the same, and back ═══
  j := public.agent_doubles();
  n := n + 1; if not coalesce((exists (select 1 from jsonb_array_elements(j->'pairs') e where e->>'kind' = 'person' and e->>'a' = least(c3, c4)::text and e->>'a_name' ilike 'Robin%' and e->>'why' = 'Same name, same home')), false) then bad := bad || 'the list names both and why; '; end if;
  perform public.agent_double_tell('person', c4, c3, true); perform public.agent_double_tell('person', c3, c4, true);
  n := n + 1; if not coalesce(((select count(*) from public.doubles_told_apart t where t.kind = 'person' and t.a = least(c3, c4) and t.b = greatest(c3, c4) and t.told_by = 'rb-db-agent@example.com') = 1), false) then bad := bad || 'kept once, smaller first, with who and when; '; end if;
  j := public.agent_doubles();
  n := n + 1; if not coalesce((not exists (select 1 from jsonb_array_elements(j->'pairs') e where e->>'a' = least(c3, c4)::text) and exists (select 1 from jsonb_array_elements(j->'told') e where e->>'a' = least(c3, c4)::text)), false) then bad := bad || 'told apart: off the list, and in the fold; '; end if;
  n := n + 1; if not coalesce((public.agent_double_get('person', c3, c4)->>'state' = 'gone'), false) then bad := bad || 'a pair told apart is not opened; '; end if;
  j2 := public.agent_person_double_join(c3, c4, 'x'); n := n + 1; if not coalesce((j2->>'state' = 'gone'), false) then bad := bad || 'and is never joined; '; end if;
  perform public.agent_double_tell('person', c3, c4, false);
  n := n + 1; if not coalesce((exists (select 1 from public.doubles_pairs() d where c3 in (d.a, d.b))), false) then bad := bad || 'his undo brings it back; '; end if;
  n := n + 1; begin perform public.agent_double_tell('street', c3, c4, true); bad := bad || 'an unknown kind: WAS ALLOWED; '; exception when others then if position('Unknown kind' in sqlerrm) = 0 then bad := bad || 'an unknown kind: refused in other words (' || sqlerrm || '); '; end if; end;
  n := n + 1; begin perform public.agent_double_tell('person', c3, c3, true); bad := bad || 'one record twice: WAS ALLOWED; '; exception when others then if position('Nothing to save' in sqlerrm) = 0 then bad := bad || 'one record twice: refused in other words (' || sqlerrm || '); '; end if; end;
  perform set_config('request.jwt.claims', other, true);
  n := n + 1; begin perform public.agent_doubles(); bad := bad || 'the list, not Tim: WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) = 0 then bad := bad || 'the list, not Tim: refused in other words (' || sqlerrm || '); '; end if; end;
  n := n + 1; begin perform public.agent_double_get('person', c3, c4); bad := bad || 'a pair, not Tim: WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) = 0 then bad := bad || 'a pair, not Tim: refused in other words (' || sqlerrm || '); '; end if; end;
  n := n + 1; begin perform public.agent_double_tell('person', c3, c4, true); bad := bad || 'not the same, not Tim: WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) = 0 then bad := bad || 'not the same, not Tim: refused in other words (' || sqlerrm || '); '; end if; end;
  n := n + 1; begin perform public.agent_person_double_join(c3, c4, ''); bad := bad || 'a join of people, not Tim: WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) = 0 then bad := bad || 'a join of people, not Tim: refused in other words (' || sqlerrm || '); '; end if; end;
  n := n + 1; begin perform public.agent_home_double_join(h1, h2, ''); bad := bad || 'a join of homes, not Tim: WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) = 0 then bad := bad || 'a join of homes, not Tim: refused in other words (' || sqlerrm || '); '; end if; end;
  n := n + 1; begin perform public.agent_goal_double_join(h1, h2, ''); bad := bad || 'a join of goals, not Tim: WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) = 0 then bad := bad || 'a join of goals, not Tim: refused in other words (' || sqlerrm || '); '; end if; end;
  perform public.agent_double_tell('person', c3, c4, true) from (select set_config('request.jwt.claims', agent, true)) q;
  set local role authenticated; perform set_config('request.jwt.claims', other, true);
  select count(*) into k from public.doubles_told_apart; n := n + 1; if not coalesce((k = 0), false) then bad := bad || 'a client reads no pair; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  select count(*) into k from public.doubles_told_apart; n := n + 1; if not coalesce((k >= 1), false) then bad := bad || 'Tim reads them; '; end if;
  n := n + 1; begin insert into public.doubles_told_apart (kind, a, b) values ('person', least(c3, ka), greatest(c3, ka)); bad := bad || 'a write that is not the function: WAS ALLOWED; '; exception when others then if position('permission denied' in sqlerrm) = 0 then bad := bad || 'a write that is not the function: refused in other words (' || sqlerrm || '); '; end if; end;
  n := n + 1; begin delete from public.doubles_told_apart; bad := bad || 'a delete that is not the function: WAS ALLOWED; '; exception when others then if position('permission denied' in sqlerrm) = 0 then bad := bad || 'a delete that is not the function: refused in other words (' || sqlerrm || '); '; end if; end;
  n := n + 1; begin perform public.double_mark('person', c3); bad := bad || 'the inner parts are not for the page: WAS ALLOWED; '; exception when others then if position('permission denied' in sqlerrm) = 0 then bad := bad || 'the inner parts are not for the page: refused in other words (' || sqlerrm || '); '; end if; end;
  reset role;
  n := n + 1; if not coalesce((not has_function_privilege('anon', 'public.agent_doubles()', 'execute') and not has_function_privilege('anon', 'public.agent_person_double_join(uuid, uuid, text)', 'execute') and not has_function_privilege('anon', 'public.agent_home_double_join(uuid, uuid, text)', 'execute')
    and not has_function_privilege('anon', 'public.agent_goal_double_join(uuid, uuid, text)', 'execute') and not has_function_privilege('authenticated', 'public.person_join_rest(uuid, uuid, uuid)', 'execute') and not has_function_privilege('authenticated', 'public.double_take(text, uuid, uuid)', 'execute')), false) then bad := bad || 'who may call what; '; end if;

  -- ═══ joining two people, with something of every kind on the one that goes ═══
  insert into public.crm_contacts (display_name) values ('Alex Rbdb-Friend') returning id into fr;
  insert into public.crm_relationships (from_contact_id, to_contact_id, relationship) values (go, fr, 'friend');
  insert into public.crm_tags (name) values ('rb-db-tag') returning id into tg; insert into public.crm_contact_tags (contact_id, tag_id) values (go, tg);
  insert into public.crm_profiles (contact_id, profile_type, motivation, source) values (go, 'seller', 'Moving north', 'lead');
  insert into public.crm_property_links (contact_id, property_id, role, is_current, source) values (go, h1, 'owner', true, 'relab_tim'), (go, h2, 'vendor', true, 'lead');
  insert into public.crm_property_links (contact_id, property_id, role, is_current, ended_on, source) values (ka, h2, 'vendor', false, current_date - 9, 'property_people');
  -- goals: one of theirs alone, one with both of them, one the kept person has, one they told Tim about
  insert into public.leads (kind, place, property_id) values ('seller', '1 Rbdb Street', h1) returning id into g1; update public.leads set contact_id = go where id = g1;
  insert into public.person_links (contact_id, source, source_id, property_id, matched_by) values (go, 'lead', g1, h1, 'record'); perform public.lead_people_put(g1, go, 'owner', true);
  insert into public.leads (kind, place) values ('buyer', 'Rbvale') returning id into g2; update public.leads set contact_id = ka where id = g2;
  insert into public.person_links (contact_id, source, source_id, matched_by) values (ka, 'lead', g2, 'record'); perform public.lead_people_put(g2, ka, 'buyer', true); perform public.lead_people_put(g2, go, 'family', false);
  insert into public.leads (kind, place, told_by_contact_id) values ('buyer', 'Rbtown', go) returning id into g3;
  insert into public.crm_tasks (title, contact_id, lead_id) values ('RB ring', go, g1), ('RB post', go, null);
  insert into public.crm_communications (channel, summary) values ('call', 'RB one') returning id into m1; insert into public.crm_communications (channel, summary) values ('call', 'RB both') returning id into m2;
  insert into public.crm_communication_links (communication_id, contact_id, role) values (m1, go, 'about'), (m2, go, 'about'), (m2, ka, 'about');
  insert into public.property_documents (contact_id, kind, name, path, bucket, source, created_by) values (go, 'Photo', 'rb.jpg', 'people/' || go || '/photos/rb.jpg', 'property-files', 'uploaded', 'rb-db-agent@example.com') returning id into d1;
  insert into public.property_people (property_id, position, legal_name, email, role) values (h3, 1, 'Samuel Rbdb', 'rb-db-b@example.com', 'owner') returning id into pp;
  if (select l.contact_id from public.person_links l where l.source = 'property_people' and l.source_id = pp) is distinct from go then
    update public.person_links set contact_id = go, doubt = null, doubt_contact_id = null where source = 'property_people' and source_id = pp; update public.property_people set contact_id = go where id = pp; end if;
  insert into public.first_visits (id, property_id, started_from) values (v1, h3, 'address'); insert into public.first_visit_people (id, first_visit_id, contact_id) values (gen_random_uuid(), v1, go);
  insert into public.qa_answers (question_key, contact_id, value, source, by_vendor) select q.key, go, '"RB"'::jsonb, 'appointment_confirmation', false from public.qa_questions q limit 1;
  insert into public.report_signups (token_hash, first_name, last_name, email, via, tag, net_hash, contact_id) values (repeat('db', 32), 'Sam', 'Rbdb', 'rb-db-b@example.com', 'online', '', repeat('db', 32), go) returning id into su;
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (fr, 'lawyer_link', gen_random_uuid(), 'name', 'Same name', go) returning id into lk;
  x := (select md5(t::text) from public.property_people t where t.id = pp);

  j := public.agent_double_get('person', ka, go);
  j2 := case when j->'a'->>'id' = ka::text then j->'a' else j->'b' end;
  n := n + 1; if not coalesce((j->>'state' = 'ready' and j->>'stop' = '' and j2->'keep'->>'ok' = 'true'), false) then bad := bad || 'the pair can be joined; '; end if;
  n := n + 1; if not coalesce((j2->'keep'->'emails' = '["rb-db-a@example.com", "rb-db-b@example.com"]'::jsonb), false) then bad := bad || 'the screen names the emails the kept record will have; '; end if;
  n := n + 1; if not coalesce((j2->'keep'->'moves' @> '["the note", "1 email", "2 goals", "2 calls and visits", "1 next step", "what they want", "1 photo or document", "1 person around them", "the sales report sign-up"]'::jsonb), false) then bad := bad || 'what moves is told: ' || coalesce(((j2->'keep'->'moves')::text)::text, '') || '; '; end if;
  n := n + 1; if not coalesce((exists (select 1 from jsonb_array_elements_text(j2->'keep'->'stays') s where s like 'Where the two differ, Sam Rbdb keeps%saved as Sam Rbdb-Test%') and exists (select 1 from jsonb_array_elements_text(j2->'keep'->'stays') s where s like '%no to emails%')), false) then bad := bad || 'what differs, and the opt-out, are told; '; end if;
  n := n + 1; if not coalesce(((case when j->'a'->>'id' = go::text then j->'a' else j->'b' end)->'lines' @> '["Owns 3 homes", "1 note", "No emails from you"]'::jsonb), false) then bad := bad || 'the lines on a side: ' || coalesce((((case when j->'a'->>'id' = go::text then j->'a' else j->'b' end)->'lines')::text)::text, '') || '; '; end if;
  -- a change between looking and tapping: nothing is joined and the pair comes back
  update public.crm_contacts set notes = 'Likes the sun and the sea.' where id = go;
  j2 := public.agent_person_double_join(ka, go, j->>'seen');
  n := n + 1; if not coalesce((j2->>'state' = 'changed' and j2->'now'->>'state' = 'ready' and (select archived_at from public.crm_contacts where id = go) is null), false) then bad := bad || 'a change since he looked: nothing is joined; '; end if;
  insert into public.crm_communications (channel, summary) values ('call', 'RB late') returning id into m3; seen := j2->'now'->>'seen'; insert into public.crm_communication_links (communication_id, contact_id, role) values (m3, go, 'about');
  j2 := public.agent_person_double_join(ka, go, seen); n := n + 1; if not coalesce((j2->>'state' = 'changed'), false) then bad := bad || 'a new call since counts as a change; '; end if;
  n := n + 1; begin perform public.agent_person_double_join(ka, ka, seen); bad := bad || 'one person with themself: WAS ALLOWED; '; exception when others then if position('Choose the one to keep' in sqlerrm) = 0 then bad := bad || 'one person with themself: refused in other words (' || sqlerrm || '); '; end if; end;
  seen := j2->'now'->>'seen';

  -- something newer that joining does not know: with a key, and without one
  create table public.rb_db_newer (id uuid primary key default gen_random_uuid(), who uuid references public.crm_contacts(id)); insert into public.rb_db_newer (who) values (go);
  j2 := public.agent_double_get('person', ka, go); j2 := case when j2->'a'->>'id' = ka::text then j2->'a' else j2->'b' end;
  n := n + 1; if not coalesce((j2->'keep'->>'ok' = 'false' and j2->'keep'->>'why' like '%something newer%(rb db newer)%'), false) then bad := bad || 'a new key with a row for them stops it, in plain words; '; end if;
  j2 := public.agent_person_double_join(ka, go, public.agent_double_get('person', ka, go)->>'seen'); n := n + 1; if not coalesce((j2->>'state' = 'changed' and (select who from public.rb_db_newer) = go), false) then bad := bad || 'and nothing is moved by guess; '; end if;
  alter table public.rb_db_newer drop constraint rb_db_newer_who_fkey; j2 := public.agent_double_get('person', ka, go); j2 := case when j2->'a'->>'id' = ka::text then j2->'a' else j2->'b' end; n := n + 1; if not coalesce((j2->'keep'->>'ok' = 'false'), false) then bad := bad || 'and so does a column with no key; '; end if;
  drop table public.rb_db_newer; create table public.rb_db_newer (id uuid primary key default gen_random_uuid(), who uuid[]); insert into public.rb_db_newer (who) values (array[go]);
  j2 := public.agent_double_get('person', ka, go); j2 := case when j2->'a'->>'id' = ka::text then j2->'a' else j2->'b' end; n := n + 1; if not coalesce((j2->'keep'->>'ok' = 'false'), false) then bad := bad || 'and a list of ids; '; end if; drop table public.rb_db_newer;

  select count(*) into k from public.crm_communication_links; perform set_config('rb.links', k::text, true);
  j := public.agent_double_get('person', ka, go); n := n + 1; if not coalesce((j->>'seen' = seen), false) then bad := bad || 'the same rows give the same mark; '; end if;
  j2 := public.agent_person_double_join(ka, go, seen);
  n := n + 1; if not coalesce((j2->>'state' = 'joined' and j2->>'id' = ka::text), false) then bad := bad || 'joined: ' || coalesce((j2::text)::text, '') || '; '; end if;
  select * into r from public.crm_contacts where id = ka;
  n := n + 1; if not coalesce((r.display_name = 'Sam Rbdb' and r.legal_name = 'Samuel Rbdb' and r.relationship = 'contact' and r.how_met = 'open_home'), false) then bad := bad || 'blanks are filled and the kept name stays; '; end if;
  n := n + 1; if not coalesce((r.marketing_consent = 'opted_out' and r.consent_source = 'Said so by phone'), false) then bad := bad || 'an opt-out on either stays an opt-out; '; end if;
  n := n + 1; if not coalesce((r.notes like 'Kept note.%' and r.notes like '%From the record joined on%saved as Sam Rbdb-Test%' and r.notes like '%their notes: Likes the sun and the sea.%' and r.notes !~ 'Joined to another record'), false) then bad := bad || 'the notes are kept, each with its date; '; end if;
  n := n + 1; if not coalesce(((length(r.notes) - length(replace(r.notes, 'Likes the sun', ''))) = length('Likes the sun')), false) then bad := bad || 'and written once; '; end if;
  n := n + 1; if not coalesce(((select count(*) from public.crm_contact_methods m where m.contact_id = ka) = 4 and (select bool_and(m.opted_out_at is not null) from public.crm_contact_methods m where m.contact_id = ka and m.kind in ('mobile', 'phone'))), false) then bad := bad || 'every way to reach them, and the opted out number is out in both spellings; '; end if;
  n := n + 1; if not coalesce(((select count(*) from public.crm_contact_methods m where m.contact_id = ka and m.is_primary and m.kind = 'email') = 1), false) then bad := bad || 'one main email; '; end if;
  n := n + 1; if not coalesce(((select contact_id from public.leads where id = g1) = ka and (select contact_id from public.lead_people where lead_id = g1) = ka and (select contact_id from public.person_links where source = 'lead' and source_id = g1) = ka), false) then bad := bad || 'their goal follows; '; end if;
  n := n + 1; if not coalesce(((select count(*) from public.lead_people where lead_id = g2) = 1 and (select contact_id from public.lead_people where lead_id = g2) = ka and (select connect_first and part = 'buyer' from public.lead_people where lead_id = g2)), false) then bad := bad || 'a goal with both of them has one of them; '; end if;
  n := n + 1; if not coalesce(((select told_by_contact_id from public.leads where id = g3) = ka and (select connected_at from public.leads where id = g1) is not null), false) then bad := bad || 'who told him, and a goal connected already stays connected; '; end if;
  n := n + 1; if not coalesce(((select count(*) from public.crm_tasks where contact_id = ka and title like 'RB %') = 2), false) then bad := bad || 'steps follow; '; end if;
  n := n + 1; if not coalesce(((select count(*) from public.crm_communication_links where contact_id = ka and communication_id in (m1, m2, m3)) = 3 and (select count(*)::text from public.crm_communication_links) = current_setting('rb.links')), false) then bad := bad || 'calls and visits follow, none lost and none repeated; '; end if;
  n := n + 1; if not coalesce(((select contact_id from public.property_documents where id = d1) = ka and (select path from public.property_documents where id = d1) = 'people/' || go || '/photos/rb.jpg'), false) then bad := bad || 'their photo follows, and stays where it is kept; '; end if;
  n := n + 1; if not coalesce(((select to_contact_id from public.crm_relationships where from_contact_id = ka) = fr and exists (select 1 from public.crm_contact_tags where contact_id = ka and tag_id = tg) and exists (select 1 from public.crm_profiles where contact_id = ka and motivation = 'Moving north')), false) then bad := bad || 'people around them, tags and what they want follow; '; end if;
  n := n + 1; if not coalesce(((select is_current from public.crm_property_links where contact_id = ka and property_id = h1 and role = 'owner') and not (select is_current from public.crm_property_links where contact_id = ka and property_id = h2 and role = 'vendor')), false) then bad := bad || 'the places follow, and a link a file ended is not started again; '; end if;
  n := n + 1; if not coalesce((not exists (select 1 from public.crm_property_links where contact_id = go and is_current)), false) then bad := bad || 'the archived record owns nothing now; '; end if;
  n := n + 1; if not coalesce(((select contact_id from public.property_people where id = pp) = ka and (select legal_name || email from public.property_people where id = pp) = 'Samuel Rbdbrb-db-b@example.com'), false) then bad := bad || 'the row on the file is them, with the name and email as typed; '; end if;
  n := n + 1; if not coalesce(((select contact_id from public.first_visit_people where first_visit_id = v1) = ka and (select contact_id from public.report_signups where id = su) = ka and not exists (select 1 from public.qa_answers where contact_id = go)), false) then bad := bad || 'the visit, the sign-up and the answers follow; '; end if;
  n := n + 1; if not coalesce(((select doubt_contact_id from public.person_links where id = lk) = ka and (select doubt from public.person_links where id = lk) = 'Same name'), false) then bad := bad || 'a question about them now names the one kept; '; end if;
  n := n + 1; if not coalesce((not exists (select 1 from public.person_links where contact_id = go or doubt_contact_id = go)), false) then bad := bad || 'nothing still points at the one that went; '; end if;
  select * into r from public.crm_contacts where id = go;
  n := n + 1; if not coalesce((r.archived_at is not null and r.status = 'archived' and r.archived_by is null and r.custom->>'joined_to' = ka::text and public.person_kept(go) = ka), false) then bad := bad || 'the other is archived and says which it joined; '; end if;
  n := n + 1; if not coalesce((r.custom->'joined'->'moved'->'leads.contact_id' = jsonb_build_array(g1) and r.custom->'joined'->'moved' ? 'crm_communication_links.contact_id' and r.custom->'joined'->'kept_before'->'record'->>'notes' = 'Kept note.' and r.custom->'joined'->>'by' = 'rb-db-agent@example.com' and jsonb_array_length(r.custom->'joined'->'kept_before'->'shared_goals') = 1), false) then bad := bad || 'it holds what moved and from where; '; end if;
  n := n + 1; if not coalesce(((select count(*) from public.crm_contact_methods where contact_id = go) = 2), false) then bad := bad || 'its own numbers and emails are still on it; '; end if;
  n := n + 1; begin perform public.agent_person_restore(go); bad := bad || 'bringing a joined person back: WAS ALLOWED; '; exception when others then if position('stays archived' in sqlerrm) = 0 then bad := bad || 'bringing a joined person back: refused in other words (' || sqlerrm || '); '; end if; end;
  n := n + 1; if not coalesce((not exists (select 1 from public.doubles_pairs() d where go in (d.a, d.b))), false) then bad := bad || 'and the pair is gone; '; end if;
  n := n + 1; if not coalesce(((select count(*) from public.email_log) = mail0), false) then bad := bad || 'nothing was emailed; '; end if;

  -- ═══ what is formal: one side must be the one kept, and both can't be joined ═══
  perform public.agent_double_tell('person', c3, c4, false);
  insert into public.agreements (address, status, property_id) values ('3 Rbdb Street, Rbton', 'draft', h3) returning id into ag;
  insert into public.agreement_people (agreement_id, position, legal_name, email) values (ag, 1, 'Robin Rbdb', 'rb-db-c@example.com') returning id into u; update public.agreement_people set contact_id = c4 where id = u;
  j := public.agent_double_get('person', c3, c4); j2 := case when j->'a'->>'id' = c3::text then j->'a' else j->'b' end; n := n + 1; if not coalesce((j2->'keep'->>'ok' = 'true'), false) then bad := bad || 'a draft agreement is not formal; '; end if;
  update public.agreements set status = 'sent', sent_at = now() where id = ag;
  j := public.agent_double_get('person', c3, c4); j2 := case when j->'a'->>'id' = c3::text then j->'a' else j->'b' end;
  n := n + 1; if not coalesce((j->>'stop' = '' and j2->'keep'->>'ok' = 'false' and j2->'keep'->>'why' = 'The other record is on an agreement that was sent or signed, so that one must be kept'), false) then bad := bad || 'a sent agreement: that one must be kept: ' || coalesce(((j2->'keep'->>'why'))::text, '') || '; '; end if;
  n := n + 1; if not coalesce(((case when j->'a'->>'id' = c4::text then j->'a' else j->'b' end)->'keep'->>'ok' = 'true'), false) then bad := bad || 'and it can be; '; end if;
  j2 := public.agent_person_double_join(c3, c4, j->>'seen'); n := n + 1; if not coalesce((j2->>'state' = 'changed' and (select archived_at from public.crm_contacts where id = c4) is null), false) then bad := bad || 'the database holds to it; '; end if;
  update public.crm_contacts set aml_status = 'verified' where id = c3;
  j := public.agent_double_get('person', c3, c4); n := n + 1; if not coalesce((j->>'stop' like 'These two can''t be joined, because both have something that has to stay as it is.%'), false) then bad := bad || 'both formal: refused, and it says why: ' || coalesce(((j->>'stop'))::text, '') || '; '; end if;
  j2 := public.agent_person_double_join(c4, c3, j->>'seen'); n := n + 1; if not coalesce((j2->>'state' = 'changed' and (select count(*) from public.crm_contacts where id in (c3, c4) and archived_at is null) = 2), false) then bad := bad || 'both formal: the database refuses either way; '; end if;
  update public.crm_contacts set aml_status = 'none' where id = c3; x := (select md5(t::text) from public.agreement_people t where t.id = u);
  j := public.agent_double_get('person', c3, c4); j2 := public.agent_person_double_join(c4, c3, j->>'seen'); n := n + 1; if not coalesce((j2->>'state' = 'joined' and (select md5(t::text) from public.agreement_people t where t.id = u) = x), false) then bad := bad || 'kept the right way round, and the sent row is untouched; '; end if;

  -- ═══ homes ═══
  insert into public.properties (address) values ('14 Rbdb Road, Rbvale, Dunedin') returning id into f1; insert into public.properties (address) values ('14 Rbdb Rd, Rbvale, Dunedin') returning id into f2;
  n := n + 1; if not coalesce(((select d.why from public.doubles_pairs() d where d.kind = 'home' and f1 in (d.a, d.b)) = 'Same address, written two ways'), false) then bad := bad || 'one address written two ways; '; end if;
  insert into public.properties (address) values ('15 Rbdb Rd, Rbvale, Dunedin') returning id into h4; n := n + 1; if not coalesce((not exists (select 1 from public.doubles_pairs() d where h4 in (d.a, d.b))), false) then bad := bad || 'the house next door is not a double; '; end if;
  insert into public.property_events (property_id, actor, kind, detail) values (f2, 'rb', 'filed_as_different', jsonb_build_object('like', jsonb_build_array(jsonb_build_object('id', f1)))) returning id into k;
  n := n + 1; if not coalesce((not exists (select 1 from public.doubles_pairs() d where f1 in (d.a, d.b))), false) then bad := bad || 'filed as a different home: never shown; '; end if;
  insert into public.properties (address) values ('16 Rbdb Road, Rbvale, Dunedin') returning id into f1; insert into public.properties (address, found) values ('16 Rbdb Rd, Rbvale, Dunedin', '{}') returning id into f2;
  insert into public.crm_contacts (display_name) values ('Pat Rbdb') returning id into c3; insert into public.crm_contacts (display_name) values ('Kim Rbdb') returning id into c4;
  insert into public.property_documents (property_id, kind, name, path, bucket, source, created_by) values (f2, 'Photo', 'a.jpg', 'properties/' || f2 || '/photos/a.jpg', 'property-files', 'uploaded', 'rb-db-agent@example.com') returning id into d1;
  insert into public.property_documents (property_id, kind, name, path, bucket, source, created_by) values (f2, 'LIM report', 'l.pdf', 'properties/' || f2 || '/docs/l.pdf', 'property-files', 'uploaded', 'rb-db-agent@example.com') returning id into d2;
  insert into public.property_people (property_id, position, legal_name, email) values (f1, 1, 'Pat Rbdb', 'rb-db-pat@example.com') returning id into pp;
  insert into public.property_people (property_id, position, legal_name, email) values (f2, 1, 'Pat Rbdb', 'rb-db-pat@example.com') returning id into pp2;
  insert into public.property_people (property_id, position, legal_name, email) values (f2, 2, 'Kim Rbdb', 'rb-db-kim@example.com') returning id into pp3;
  insert into public.leads (kind, place, property_id) values ('seller', '16 Rbdb Rd', f2) returning id into g1; update public.leads set contact_id = c3 where id = g1; perform public.lead_people_put(g1, c3, 'owner', true);
  insert into public.crm_tasks (title, lead_id, property_id) values ('RB home step', g1, f2); insert into public.crm_communications (channel, summary) values ('call', 'RB home') returning id into m1; insert into public.crm_communication_links (communication_id, property_id, role) values (m1, f2, 'about');
  insert into public.appraisal_views (property_id, address, title) values (f2, '16 Rbdb Rd, Rbvale, Dunedin', 'RB draft') returning id into ap;
  insert into public.prelistings (address, contact_name, contact_email, property_id, status) values ('16 Rbdb Rd, Rbvale, Dunedin', 'Kim Rbdb', 'rb-db-kim@example.com', f2, 'appraisal') returning id into u;
  insert into public.crm_property_links (contact_id, property_id, role) values (c4, f2, 'occupier') on conflict do nothing;
  j := public.agent_double_get('home', f1, f2); j2 := (case when j->'a'->>'id' = f1::text then j->'a' else j->'b' end)->'keep';
  n := n + 1; if not coalesce((j2->>'ok' = 'true' and j2->'moves' @> '["1 photo", "1 document", "1 goal", "1 person", "1 call or visit", "1 draft appraisal", "the appointment"]'::jsonb), false) then bad := bad || 'what moves with a home: ' || coalesce(((j2->'moves')::text)::text, '') || '; '; end if;
  n := n + 1; if not coalesce((exists (select 1 from jsonb_array_elements_text(j2->'stays') s where s = 'Pat Rbdb is already on the one you keep, so is not added again.') and j2->'emails' = '["rb-db-kim@example.com", "rb-db-pat@example.com"]'::jsonb), false) then bad := bad || 'the person on both is told, and the emails that will open it; '; end if;
  select md5(string_agg(e::text, '' order by e.id)) into events0 from public.property_document_events e where e.property_id = f2;
  if exists (select 1 from pg_attribute a where a.attrelid = 'public.properties'::regclass and a.attname = 'replaced_by' and not a.attisdropped) then
    execute 'update public.properties set replaced_by = $1 where id = $2' using f2, h3; end if;
  j2 := public.agent_home_double_join(f1, f2, j->>'seen');
  n := n + 1; if not coalesce((j2->>'state' = 'joined'), false) then bad := bad || 'the homes are joined: ' || coalesce((j2::text)::text, '') || '; '; end if;
  -- the Diary's pointer, only where its migration is on (locally: a copy of dj_tpl with the column added, see data-care-2-rollback.js)
  if exists (select 1 from pg_attribute a where a.attrelid = 'public.properties'::regclass and a.attname = 'replaced_by' and not a.attisdropped) then
    execute 'select replaced_by from public.properties where id = $1' into lk using f2; n := n + 1; if not coalesce((lk = f1), false) then bad := bad || 'the home that went points at the one kept; '; end if;
    execute 'select replaced_by from public.properties where id = $1' into lk using f1; n := n + 1; if not coalesce((lk is null), false) then bad := bad || 'and the one kept points nowhere; '; end if;
    execute 'select replaced_by from public.properties where id = $1' into lk using h3; n := n + 1; if not coalesce((lk = f1), false) then bad := bad || 'and one that went before follows on; '; end if;
  end if;
  n := n + 1; if not coalesce(((select count(*) from public.property_documents where property_id = f1) = 2 and (select path from public.property_documents where id = d1) = 'properties/' || f2 || '/photos/a.jpg'), false) then bad := bad || 'photos and documents move, and stay where they are kept; '; end if;
  n := n + 1; if not coalesce(((select md5(string_agg(e::text, '' order by e.id)) from public.property_document_events e where e.property_id = f2) = events0 and (select count(*) from public.property_document_events where document_id = d1 and property_id = f1 and kind = 'changed' and detail->'home'->>'from' = f2::text) = 1), false) then bad := bad || 'the history stays as it was, with a line for the move; '; end if;
  n := n + 1; if not coalesce(((select property_id from public.property_people where id = pp3) = f1 and (select property_id from public.property_people where id = pp2) = f2 and (select count(*) from public.property_people where property_id = f1) = 2 and (select position from public.property_people where id = pp3) = 2 and (select role from public.property_people where id = pp3) = 'owner'), false) then bad := bad || 'Kim comes across, Pat is not added twice; '; end if;
  n := n + 1; if not coalesce(((select property_id = f1 and place = '16 Rbdb Road, Rbvale, Dunedin' and became_file_at is not null and status = 'open' from public.leads where id = g1) and (select property_id from public.crm_tasks where title = 'RB home step') = f1 and (select property_id from public.crm_communication_links where communication_id = m1) = f1), false) then bad := bad || 'goal, step and call follow; '; end if;
  n := n + 1; if not coalesce(((select property_id from public.appraisal_views where id = ap) = f1 and (select property_id from public.prelistings where id = u) = f1), false) then bad := bad || 'the draft appraisal and the appointment follow; '; end if;
  n := n + 1; if not coalesce(((select is_current from public.crm_property_links where contact_id = c4 and property_id = f1 and role = 'occupier') and not exists (select 1 from public.crm_property_links where property_id = f2 and is_current)), false) then bad := bad || 'who lives there follows, and ends on the one that went; '; end if;
  select * into r from public.record_shelf where kind = 'property' and record_id = f2;
  n := n + 1; if not coalesce((r.state = 'removed' and r.kept->>'joined_to' = f1::text and r.kept->>'address' = '16 Rbdb Rd, Rbvale, Dunedin' and r.kept->'joined'->'moved'->'property_documents.property_id' @> to_jsonb(array[d1, d2]) and (select address from public.properties where id = f2) = ''), false) then bad := bad || 'the other is in Removed and holds what moved; '; end if;
  n := n + 1; begin perform public.agent_property_shelve(f2, 'restore'); bad := bad || 'Bring it back on a joined file: WAS ALLOWED; '; exception when others then if position('This file was joined to 16 Rbdb Road, Rbvale, Dunedin, so it stays in Removed' in sqlerrm) = 0 then bad := bad || 'Bring it back on a joined file: refused in other words (' || sqlerrm || '); '; end if; end;
  n := n + 1; begin insert into public.property_documents (property_id, kind, name, path, bucket, source, created_by) values (f2, 'Photo', 'b.jpg', 'properties/' || f2 || '/photos/b.jpg', 'property-files', 'uploaded', 'rb'); bad := bad || 'a late photo for a joined file: WAS ALLOWED; '; exception when others then if position('This property file was joined to 16 Rbdb Road' in sqlerrm) = 0 then bad := bad || 'a late photo for a joined file: refused in other words (' || sqlerrm || '); '; end if; end;
  update public.property_documents set caption = 'RB caption' where id = d1; n := n + 1; if not coalesce(((select caption from public.property_documents where id = d1) = 'RB caption'), false) then bad := bad || 'a moved photo can still be captioned; '; end if;
  n := n + 1; begin update public.property_documents set property_id = h1 where id = d1; bad := bad || 'a document moved by anything but a join: WAS ALLOWED; '; exception when others then if position('can''t change' in sqlerrm) = 0 then bad := bad || 'a document moved by anything but a join: refused in other words (' || sqlerrm || '); '; end if; end;
  perform set_config('app.home_join', 'on', true);
  n := n + 1; begin update public.property_documents set path = 'properties/' || f1 || '/photos/a.jpg' where id = d1; bad := bad || 'a path, even while joining: WAS ALLOWED; '; exception when others then if position('can''t change' in sqlerrm) = 0 then bad := bad || 'a path, even while joining: refused in other words (' || sqlerrm || '); '; end if; end;
  insert into public.property_documents (property_id, kind, name, path, bucket, source, created_by) values (h1, 'Agency agreement', 's.pdf', 'properties/' || h1 || '/generated/s.pdf', 'property-files', 'generated', 'system') returning id into u;
  n := n + 1; begin update public.property_documents set property_id = f1 where id = u; bad := bad || 'a signed document, even while joining: WAS ALLOWED; '; exception when others then if position('A signed document is kept exactly as it was filed' in sqlerrm) = 0 then bad := bad || 'a signed document, even while joining: refused in other words (' || sqlerrm || '); '; end if; end;
  perform set_config('app.home_join', 'off', true);
  -- only one of each: the kept home keeps its own, and it is said before he taps
  insert into public.properties (address) values ('18 Rbdb Road, Rbvale, Dunedin') returning id into f1; insert into public.properties (address) values ('18 Rbdb Rd, Rbvale, Dunedin') returning id into f2; v1 := gen_random_uuid(); v2 := gen_random_uuid();
  insert into public.first_visits (id, property_id, started_from) values (v1, f1, 'address'), (v2, f2, 'address');
  j := public.agent_double_get('home', f1, f2); j2 := (case when j->'a'->>'id' = f1::text then j->'a' else j->'b' end)->'keep';
  n := n + 1; if not coalesce((exists (select 1 from jsonb_array_elements_text(j2->'stays') s where s like 'Both have a First visit or rooms.%')), false) then bad := bad || 'two First visits: said first; '; end if;
  j2 := public.agent_home_double_join(f1, f2, j->>'seen'); n := n + 1; if not coalesce((j2->>'state' = 'joined' and (select property_id from public.first_visits where id = v2) = f2 and (select property_id from public.first_visits where id = v1) = f1), false) then bad := bad || 'and each stays where it was; '; end if;
  declare f1 uuid; f2 uuid; u uuid; ag uuid; c3 uuid; c4 uuid; x text; begin
  -- who could open the one he keeps: an appointment's email opens its file too, so it is said, even with nobody to add
  insert into public.properties (address, title_ref) values ('24 Rbdb Road, Rbvale, Dunedin', 'RB24/1') returning id into f1; insert into public.properties (address) values ('24 Rbdb Rd, Rbvale, Dunedin') returning id into f2;
  insert into public.property_people (property_id, position, legal_name) values (f1, 1, 'Pat Rbdb');
  insert into public.property_people (property_id, position, legal_name, email, phone) values (f2, 1, 'Pat Rbdb', 'rb-db-pat2@example.com', '021 000 0777');
  insert into public.prelistings (address, contact_name, contact_email, property_id, status) values ('24 Rbdb Rd, Rbvale, Dunedin', 'Pat Rbdb', 'RB-db-pat2@example.com', f2, 'appraisal') returning id into u;
  j := public.agent_double_get('home', f1, f2); j2 := (case when j->'a'->>'id' = f1::text then j->'a' else j->'b' end)->'keep';
  n := n + 1; if not coalesce((j2->'emails' = '["rb-db-pat2@example.com"]'::jsonb and j2->'moves' @> '["the appointment"]'::jsonb), false) then bad := bad || 'the email that comes with an appointment is told: ' || coalesce((j2::text)::text, '') || '; '; end if;
  n := n + 1; if not coalesce((j2->'stays' @> '["For Pat Rbdb, the one you keep has no email or phone number. The other one has rb-db-pat2@example.com and 021 000 0777: add it yourself if you want it there."]'::jsonb), false) then bad := bad || 'a way to reach them left behind is told: ' || coalesce(((j2->'stays')::text)::text, '') || '; '; end if;
  -- the same, but Tim took that person off the one he keeps: the appointment stays behind, and says why
  update public.property_people set role = 'former', email = 'rb-db-pat2@example.com' where property_id = f1;
  j := public.agent_double_get('home', f1, f2); j2 := (case when j->'a'->>'id' = f1::text then j->'a' else j->'b' end)->'keep';
  n := n + 1; if not coalesce((j2->'emails' = '[]'::jsonb and not j2->'moves' @> '["the appointment"]'::jsonb and j2->'stays' @> '["Pat Rbdb was taken off the one you keep, so is not added again.", "The other one''s appointment is with Pat Rbdb, who was taken off the one you keep, so it stays on the file in Removed."]'::jsonb), false) then bad := bad || 'someone taken off is told truly: ' || coalesce((j2::text)::text, '') || '; '; end if;
  -- taken off under another email, or with none: the same person still, so the appointment stays behind
  update public.property_people set email = 'rb-db-old@example.com' where property_id = f1;
  n := n + 1; if not coalesce((public.home_appointment_off(f1, f2) = 'Pat Rbdb'), false) then bad := bad || 'someone taken off, known by name; '; end if;
  update public.property_people set email = '' where property_id = f1; n := n + 1; if not coalesce((public.home_appointment_off(f1, f2) = 'Pat Rbdb'), false) then bad := bad || 'someone taken off, with no email there; '; end if;
  -- the whole of it, by the plan and the join: taken off under an old email, back on the double under a new one
  declare f1 uuid; f2 uuid; u uuid; ag uuid; begin
    insert into public.properties (address) values ('26 Rbdb Road, Rbvale, Dunedin') returning id into f1; insert into public.properties (address) values ('26 Rbdb Rd, Rbvale, Dunedin') returning id into f2;
    insert into public.property_people (property_id, position, legal_name, email, role) values (f1, 1, 'Ari Rbdb', 'rb-db-ari-old@example.com', 'former');
    insert into public.prelistings (address, contact_name, contact_email, property_id, status) values ('26 Rbdb Rd, Rbvale, Dunedin', 'Ari Rbdb', 'rb-db-ari-new@example.com', f2, 'appraisal');
    j := public.agent_double_get('home', f1, f2); j2 := (case when j->'a'->>'id' = f1::text then j->'a' else j->'b' end)->'keep';
    x := (j2->'emails')::text || (j2->'moves')::text || (public.agent_home_double_join(f1, f2, j->>'seen')->>'state');
    x := x || (select count(*) from public.property_people y where y.property_id = f1 and y.role <> 'former') || (select count(*) from public.prelistings y where y.property_id = f1);
    raise exception using errcode = 'RB001'; exception when sqlstate 'RB001' then null; end;
  n := n + 1; if not coalesce((x = '[][]joined00'), false) then bad := bad || 'someone taken off never comes back by a join: ' || coalesce((x)::text, '') || '; '; end if;
  -- a First visit, its rooms or a disclosures check writes onto its own file as it is saved, so none of them moves: that file is kept
  declare f1 uuid; f2 uuid; u uuid := gen_random_uuid(); begin
    insert into public.properties (address) values ('28 Rbdb Road, Rbvale, Dunedin') returning id into f1; insert into public.properties (address) values ('28 Rbdb Rd, Rbvale, Dunedin') returning id into f2;
    insert into public.first_visits (id, property_id, started_from) values (u, f2, 'address');
    j := public.agent_double_get('home', f1, f2); j2 := (case when j->'a'->>'id' = f1::text then j->'a' else j->'b' end)->'keep';
    x := (j2->>'why') || '|' || (j->>'stop') || '|' || (public.agent_home_double_join(f1, f2, j->>'seen')->>'state') || '|' || (public.agent_home_double_join(f2, f1, j->>'seen')->>'state');
    delete from public.first_visits where id = u;
    raise exception using errcode = 'RB001'; exception when sqlstate 'RB001' then null; end;
  n := n + 1; if not coalesce((x = 'The other one has a First visit or rooms, so that one must be kept||changed|joined'), false) then bad := bad || 'the file with the First visit is kept: ' || coalesce((x)::text, '') || '; '; end if;
  declare f1 uuid; f2 uuid; begin
    insert into public.properties (address) values ('30 Rbdc Road, Rbvale, Dunedin') returning id into f1; insert into public.properties (address) values ('30 Rbdc Rd, Rbvale, Dunedin') returning id into f2;
    insert into public.property_inspections (property_id, created_by) values (f2, 'rb-db-agent@example.com');
    x := public.double_plan('home', f1, f2)->>'why'; insert into public.first_visits (id, property_id, started_from) values (gen_random_uuid(), f1, 'address');
    x := x || '|' || (public.agent_double_get('home', f1, f2)->>'stop');
    raise exception using errcode = 'RB001'; exception when sqlstate 'RB001' then null; end;
  n := n + 1; if not coalesce((x like 'The other one has a disclosures check, so that one must be kept|These two can''t be joined. To keep the first: the other one has a %'), false) then bad := bad || 'a check on one and a visit on the other: it says why: ' || coalesce((x)::text, '') || '; '; end if;
  -- an appointment on the one kept that opens nothing (closed, or before this time round) never hides an email that will
  update public.property_people set role = 'owner' where property_id = f1; insert into public.prelistings (address, contact_name, contact_email, property_id, status) values ('24 Rbdb Road, Rbvale, Dunedin', 'Kim Rbdb', 'rb-db-kim2@example.com', f1, 'closed') returning id into c3;
  delete from public.property_people where property_id = f1 and email = 'rb-db-kim2@example.com';   -- the file made them from the appointment
  insert into public.property_people (property_id, position, legal_name, email) values (f2, 2, 'Kim Rbdb', 'rb-db-kim2@example.com');
  n := n + 1; if not coalesce((public.double_plan('home', f1, f2)->'emails' = '["rb-db-kim2@example.com"]'::jsonb), false) then bad := bad || 'a closed appointment does not count as already able to: ' || coalesce(((public.double_plan('home', f1, f2)->'emails')::text)::text, '') || '; '; end if;
  delete from public.prelistings where id = c3;
  -- a draft agreement never moves: the file with one is kept, and where neither can go it says why
  insert into public.agreements (address, property_id, answers) values ('24 Rbdb Rd, Rbvale, Dunedin', f2, '{"pBed": "5", "pBath": "9"}') returning id into ag;
  j := public.agent_double_get('home', f1, f2); j2 := (case when j->'a'->>'id' = f1::text then j->'a' else j->'b' end)->'keep';
  n := n + 1; if not coalesce((j2->>'ok' = 'false' and j2->>'why' = 'The other one has a draft agreement, so that one must be kept' and j->>'stop' = ''), false) then bad := bad || 'the file with the draft must be kept: ' || coalesce(((j2->>'why') || (j->>'stop'))::text, '') || '; '; end if;
  j2 := public.agent_home_double_join(f1, f2, j->>'seen'); n := n + 1; if not coalesce((j2->>'state' = 'changed' and (select property_id from public.agreements where id = ag) = f2), false) then bad := bad || 'and the database holds to it; '; end if;
  update public.properties set stage = 'signed' where id = f1;
  j := public.agent_double_get('home', f1, f2); n := n + 1; if not coalesce((j->>'stop' like 'These two can''t be joined. To keep the first: %'), false) then bad := bad || 'neither can go: it says why, both ways: ' || coalesce(((j->>'stop'))::text, '') || '; '; end if;
  -- the kept person's own stop covers the same number arriving under another kind
  insert into public.crm_contacts (display_name) values ('Lee Rbdb') returning id into c3; insert into public.crm_contacts (display_name) values ('Lee Rbdb') returning id into c4;
  insert into public.crm_contact_methods (contact_id, kind, value, opted_out_at) values (c3, 'phone', '021 000 0888', now()); insert into public.crm_contact_methods (contact_id, kind, value) values (c4, 'mobile', '021 000 0888');
  j := public.agent_double_get('person', c3, c4); j2 := public.agent_person_double_join(c3, c4, j->>'seen');
  n := n + 1; if not coalesce((j2->>'state' = 'joined' and (select count(*) = 2 and bool_and(m.opted_out_at is not null) from public.crm_contact_methods m where m.contact_id = c3)), false) then bad := bad || 'a stop on the one kept covers the number both ways it is written; '; end if;
  -- 083's one rule, for two people no question links: they said yes on the one kept, and stopped emails at an address on the one that goes
  insert into public.crm_contacts (display_name, marketing_consent, consent_source, consent_at) values ('Jay Rbdb', 'opted_in', 'Sign-up', now() - interval '9 days') returning id into c3; insert into public.crm_contacts (display_name) values ('Jay Rbdb') returning id into c4;
  insert into public.crm_contact_methods (contact_id, kind, value) values (c3, 'mobile', '021 000 0889'), (c4, 'mobile', '021 000 0889'); insert into public.crm_contact_methods (contact_id, kind, value, opted_out_at) values (c4, 'email', 'rbdb.jay@example.com', now() - interval '1 day');
  -- and a row on the one that goes that still asks him to split a name
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (c4, 'lawyer_link', gen_random_uuid(), 'name', 'This name looks like more than one person (Jay and Kay). Split it into one record each.', null) returning id into lk;
  j := public.agent_double_get('person', c3, c4); n := n + 1; if not coalesce((j::text ~ 'said no to emails from you, so that stays a no'), false) then bad := bad || 'the page says the no stays: ' || coalesce((left(j::text, 900))::text, '') || '; '; end if;
  j2 := public.agent_person_double_join(c3, c4, j->>'seen');
  n := n + 1; if not coalesce((j2->>'state' = 'joined' and (select x.marketing_consent = 'opted_out' and x.consent_source like 'From the record joined on %: no to emails at rbdb.jay@example.com' from public.crm_contacts x where x.id = c3)), false) then bad := bad || 'a no at an address on the one that went wins over a yes here; '; end if;
  n := n + 1; if not coalesce(((select count(*) from public.crm_contact_changes x where x.contact_id = c3 and x.what = 'consent' and x.label like 'Emails from you: Yes to No%') = 1), false) then bad := bad || 'once in their history; '; end if;
  n := n + 1; if not coalesce(((select x.contact_id = c3 and x.doubt like 'This name looks like more than one person%' and x.doubt_contact_id is null and x.resolved_at is null from public.person_links x where x.id = lk)), false) then bad := bad || 'a name to split is still asked about; '; end if;
  -- a goal's question whether the two are one, when the row for them on that goal is taken first: answered by the join, never left asking about themself
  insert into public.crm_contacts (display_name) values ('Kay Rbdb') returning id into c3; insert into public.crm_contacts (display_name) values ('Kay Rbdb') returning id into c4;
  insert into public.crm_contact_methods (contact_id, kind, value) values (c3, 'mobile', '021 000 0890'), (c4, 'mobile', '021 000 0890');
  insert into public.leads (kind, place) values ('buyer', 'Rbvale') returning id into u; update public.leads set contact_id = c4 where id = u; perform public.lead_people_put(u, c4, 'buyer', true);
  delete from public.person_links x where x.contact_id = c4;
  insert into public.person_links (contact_id, source, source_id, matched_by, created_at) select c4, 'lead_person', x.id, 'new', now() - interval '1 minute' from public.lead_people x where x.lead_id = u and x.contact_id = c4;
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (c4, 'lead', u, 'name', 'Same phone number', c3) returning id into lk;
  j := public.agent_double_get('person', c3, c4); j2 := public.agent_person_double_join(c3, c4, j->>'seen');
  n := n + 1; if not coalesce((j2->>'state' = 'joined' and (select x.contact_id = c3 and x.doubt is null and x.doubt_contact_id is null and x.resolved_at is not null from public.person_links x where x.id = lk)), false) then bad := bad || 'the question on their goal is answered by the join; '; end if;
  end;
  -- formal: the one that goes must be one he could remove
  insert into public.properties (address, stage) values ('20 Rbdb Road, Rbvale, Dunedin', 'signed') returning id into f1; insert into public.properties (address) values ('20 Rbdb Rd, Rbvale, Dunedin') returning id into f2;
  insert into public.property_people (property_id, position, legal_name, email) values (f2, 1, 'Kim Rbdb', 'rb-db-kim@example.com') returning id into pp;
  j := public.agent_double_get('home', f1, f2); j2 := (case when j->'a'->>'id' = f2::text then j->'a' else j->'b' end)->'keep';
  n := n + 1; if not coalesce((j->>'stop' = '' and j2->>'ok' = 'false' and j2->>'why' = 'This file has been through signing (the other one), so that one must be kept'), false) then bad := bad || 'a signed home must be kept: ' || coalesce(((j2->>'why'))::text, '') || '; '; end if;
  j2 := public.agent_home_double_join(f2, f1, j->>'seen'); n := n + 1; if not coalesce((j2->>'state' = 'changed' and not public.property_is_removed(f1)), false) then bad := bad || 'the database holds to it; '; end if;
  j2 := public.agent_home_double_join(f1, f2, j->>'seen'); n := n + 1; if not coalesce((j2->>'state' = 'joined' and (select role = 'contact' and property_id = f1 from public.property_people where id = pp)), false) then bad := bad || 'the right way round, and a person joins a signed file as a contact; '; end if;
  insert into public.properties (address, stage) values ('20 Rbdb Rd, Rbvale, Dunedin', 'live') returning id into f2; j := public.agent_double_get('home', f1, f2);
  n := n + 1; if not coalesce((j->>'stop' like 'These two can''t be joined, because both have something signed or sent.%' and public.agent_home_double_join(f1, f2, j->>'seen')->>'state' = 'changed'), false) then bad := bad || 'both signed: refused either way; '; end if;
  -- a goal's place that isn't a file: the file is kept; two places can be joined
  insert into public.properties (address) values ('22 Rbdb Road, Rbvale, Dunedin') returning id into f1;
  perform set_config('app.lead_make', 'on', true); insert into public.properties (address, profile_only) values ('22 Rbdb Rd, Rbvale, Dunedin', true) returning id into f2; perform set_config('app.lead_make', 'off', true);
  insert into public.leads (kind, place, property_id) values ('seller', '22 Rbdb Rd', f2) returning id into g1;
  j := public.agent_double_get('home', f1, f2); j2 := (case when j->'a'->>'id' = f2::text then j->'a' else j->'b' end)->'keep'; n := n + 1; if not coalesce((j2->>'ok' = 'false' and j2->>'why' like 'The other one is a property file%'), false) then bad := bad || 'a file beside a goal''s place: the file is kept; '; end if;
  j2 := public.agent_home_double_join(f1, f2, j->>'seen'); n := n + 1; if not coalesce((j2->>'state' = 'joined' and (select property_id from public.leads where id = g1) = f1 and public.property_is_removed(f2)), false) then bad := bad || 'the goal moves to the file; '; end if;

  -- ═══ goals ═══
  insert into public.properties (address) values ('30 Rbdb Road, Rbvale, Dunedin') returning id into f1;
  insert into public.leads (kind, place, property_id, notes, said, came_from) values ('seller', '30 Rbdb Road', f1, 'Kept.', 'Might sell', 'Rbbook') returning id into g1; insert into public.leads (kind, place, property_id, notes, said, link, lockedon_added_at) values ('seller', '30 Rbdb Road', f1, 'Wants a quick sale.', 'Will sell', 'https://example.com/rb', now()) returning id into g2;
  update public.leads set contact_id = c3 where id in (g1, g2); perform public.lead_people_put(g1, c3, 'owner', true); perform public.lead_people_put(g2, c3, 'owner', true); perform public.lead_people_put(g2, c4, 'family', false);
  n := n + 1; if not coalesce(((select d.why from public.doubles_pairs() d where d.kind = 'goal' and g1 in (d.a, d.b)) = 'Same person, same home'), false) then bad := bad || 'two open goals of one kind, one person, one home; '; end if;
  update public.leads set status = 'closed', closed_at = now(), closed_reason = 'no_reply' where id = g2; n := n + 1; if not coalesce((not exists (select 1 from public.doubles_pairs() d where g1 in (d.a, d.b))), false) then bad := bad || 'a closed goal beside an open one is not a double; '; end if;
  update public.leads set status = 'open', closed_at = null, closed_reason = null where id = g2;
  insert into public.leads (kind, place, contact_id) values ('buyer', 'Rbvale', c3) returning id into g3; insert into public.leads (kind, place, contact_id) values ('buyer', 'Rbtown', c3) returning id into g4;
  n := n + 1; if not coalesce((not exists (select 1 from public.doubles_pairs() d where g3 in (d.a, d.b) or g4 in (d.a, d.b))), false) then bad := bad || 'buying in two places is two goals, and buying is not selling; '; end if;
  insert into public.crm_tasks (title, lead_id, due_at) values ('RB kept step', g1, now()), ('RB other step', g2, timestamptz '2027-01-03 12:00+13'); insert into public.crm_tasks (title, lead_id, done_at) values ('RB done step', g2, now());
  insert into public.crm_communications (channel, summary) values ('call', 'RB goal') returning id into m1; insert into public.crm_communication_links (communication_id, lead_id, contact_id, role) values (m1, g2, c3, 'about');
  insert into public.crm_profiles (contact_id, profile_type, motivation, source, lead_id) values (c3, 'seller', 'Downsizing', 'lead', g2); insert into public.property_notes (prop_key, body, audience, created_by, lead_id) values ('rb-db-key', 'RB home note', 'private', 'rb', g2);
  j := public.agent_double_get('goal', g1, g2); j2 := (case when j->'a'->>'id' = g1::text then j->'a' else j->'b' end)->'keep';
  n := n + 1; if not coalesce((j2->'moves' @> '["the notes", "1 note about the home", "1 call or visit", "1 step done", "1 more person", "what they want"]'::jsonb and exists (select 1 from jsonb_array_elements_text(j2->'stays') s where s like 'Both have a next step.%')), false) then bad := bad || 'what moves with a goal: ' || coalesce(((j2->'moves')::text)::text, '') || '; '; end if;
  j2 := public.agent_goal_double_join(g1, g2, j->>'seen'); n := n + 1; if not coalesce((j2->>'state' = 'joined'), false) then bad := bad || 'the goals are joined: ' || coalesce((j2::text)::text, '') || '; '; end if;
  select * into r from public.leads where id = g1;
  n := n + 1; if not coalesce((r.status = 'open' and r.said = 'Might sell' and r.link = 'https://example.com/rb' and r.notes like 'Kept.%From the goal joined on%next step RB other step, due 3 Jan 2027; what was said: Will sell; its notes: Wants a quick sale.%'), false) then bad := bad || 'the kept goal keeps its own, with the rest in dated notes: ' || coalesce((r.notes)::text, '') || '; '; end if;
  n := n + 1; if not coalesce(((select count(*) from public.crm_tasks where lead_id = g1 and done_at is null) = 1 and exists (select 1 from public.crm_tasks where lead_id = g1 and title = 'RB done step') and (select lead_id from public.crm_communication_links where communication_id = m1) = g1 and (select lead_id from public.crm_profiles where motivation = 'Downsizing') = g1 and (select lead_id from public.property_notes where prop_key = 'rb-db-key') = g1), false) then bad := bad || 'steps, calls, wants and notes move; '; end if;
  n := n + 1; if not coalesce(((select count(*) from public.lead_people where lead_id = g1) = 2 and (select contact_id from public.lead_people where lead_id = g1 and connect_first) = c3), false) then bad := bad || 'the other person joins it, and who to connect with first stays; '; end if;
  select * into r from public.leads where id = g2;
  n := n + 1; if not coalesce((r.status = 'closed' and r.closed_reason = 'joined' and r.closed_at is not null and r.joined->>'to' = g1::text and r.joined->'kept_before'->>'notes' = 'Kept.' and jsonb_array_length(r.joined->'moved'->'crm_tasks.lead_id') = 2 and r.contact_id = c3), false) then bad := bad || 'the other closes as joined, holding what moved; '; end if;
  n := n + 1; begin perform public.agent_lead_reopen(g2); bad := bad || 'opening a joined goal: WAS ALLOWED; '; exception when others then if position('This goal was joined to another one, so it stays closed' in sqlerrm) = 0 then bad := bad || 'opening a joined goal: refused in other words (' || sqlerrm || '); '; end if; end;
  n := n + 1; begin perform public.agent_lead_close(g1, 'joined', ''); bad := bad || 'closing a goal as joined by hand: WAS ALLOWED; '; exception when others then if position('Choose why' in sqlerrm) = 0 then bad := bad || 'closing a goal as joined by hand: refused in other words (' || sqlerrm || '); '; end if; end;
  -- two people joined, each with the same goal, are asked about next
  insert into public.crm_contacts (display_name) values ('Pat Rbdb') returning id into u; insert into public.crm_property_links (contact_id, property_id, role) values (u, f1, 'owner'), (c3, f1, 'owner') on conflict do nothing;
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '30 Rbdb Road', f1, u) returning id into g4;
  j := public.agent_double_get('person', c3, u); j2 := public.agent_person_double_join(c3, u, j->>'seen'); n := n + 1; if not coalesce((j2->>'state' = 'joined' and exists (select 1 from public.doubles_pairs() d where d.kind = 'goal' and g1 in (d.a, d.b) and g4 in (d.a, d.b))), false) then bad := bad || 'joining two people brings their two goals up as a pair; '; end if;

  -- ═══ what the jobs ahead of this one add: buyer plans (085), area reports (086), appraisals shared or withdrawn (092) ═══
  insert into public.properties (address) values ('50 Rbdb Road, Rbton') returning id into h1; insert into public.properties (address) values ('50 Rbdb Rd, Rbton') returning id into h2;
  insert into public.crm_contacts (display_name) values ('Kit Rbdb') returning id into c4; insert into public.crm_contacts (display_name) values ('Kit Rbdb') returning id into u;
  insert into public.crm_contact_methods (contact_id, kind, value) values (c4, 'mobile', '021 000 0951'), (u, 'mobile', '021 000 0951');
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '50 Rbdb Rd', h2, u) returning id into g1;
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '50 Rbdb Road', h1, c4) returning id into g2;
  insert into public.area_reports (kind, own_listing, contact_id, lead_id, property_id, started_from, for_name, typed, gave, subject, status, slug, token_hash, sent_at, sent_how)
    values ('seller', false, u, g1, h2, 'lead', 'Kit', '{bedrooms}', '{"floor_m2": 90}', '{"address":"50 Rbdb Rd, Rbton","bedrooms":3,"floor_m2":90}', 'sent', 'rbton', repeat('ab', 32), now() - interval '2 days', 'text') returning id into d1;
  perform public.area_report_mark(g1); update public.crm_contacts set last_contacted_at = now() - interval '20 days' where id = c4; update public.crm_contacts set last_contacted_at = (select sent_at from public.area_reports where id = d1) where id = u;
  perform public.agent_buyers_save(h2, 0, gen_random_uuid(), '{"summary":"RB plan"}', jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'kind', 'tim', 'name', 'RB family')));
  perform public.agent_buyers_words(h2, null, 'RB a young family');
  n := n + 1; if not coalesce((exists (select 1 from public.qa_answers where question_key = 'wd_in_mind' and property_id = h2 and source_ref = h2)), false) then bad := bad || 'the test has no words kept under the home itself; '; end if;
  -- the person: their report comes with them
  j := public.agent_double_get('person', c4, u); j2 := (case when j->'a'->>'id' = c4::text then j->'a' else j->'b' end)->'keep';
  n := n + 1; if not coalesce((j2->>'ok' = 'true' and j2->'moves' @> '["1 area report"]'), false) then bad := bad || 'an area report is not said for a person: ' || coalesce((j2::text)::text, '') || '; '; end if;
  j := public.agent_person_double_join(c4, u, j->>'seen'); n := n + 1; if not coalesce((j->>'state' = 'joined' and (select contact_id from public.area_reports where id = d1) = c4), false) then bad := bad || 'a person''s area report does not move: ' || coalesce((j::text)::text, '') || '; '; end if;
  -- the home with the buyer plan is the one kept, unless both have one
  j := public.agent_double_get('home', h1, h2); j2 := (case when j->'a'->>'id' = h1::text then j->'a' else j->'b' end)->'keep';
  n := n + 1; if not coalesce((j->>'stop' = '' and j2->>'ok' = 'false' and j2->>'why' like 'The other one has a buyer plan%'), false) then bad := bad || 'a home with a buyer plan could go: ' || coalesce((j::text)::text, '') || '; '; end if;
  j2 := public.agent_home_double_join(h1, h2, j->>'seen'); n := n + 1; if not coalesce((j2->>'state' = 'changed'), false) then bad := bad || 'a home with a buyer plan was joined away; '; end if;
  perform public.agent_buyers_save(h1, 0, gen_random_uuid(), '{"summary":"RB kept plan"}', '[]');
  j := public.agent_double_get('home', h1, h2); j2 := (case when j->'a'->>'id' = h1::text then j->'a' else j->'b' end)->'keep';
  n := n + 1; if not coalesce((j2->>'ok' = 'true' and j2->'stays' @> '["Both have a buyer plan. The other one''s stays on the file in Removed."]' and j2->'moves' @> '["1 area report"]'), false) then bad := bad || 'both with a buyer plan: ' || coalesce((j2::text)::text, '') || '; '; end if;
  perform public.agent_buyers_save(h2, 1, gen_random_uuid(), '{"summary":"RB plan again"}', '[]');
  n := n + 1; if not coalesce((public.agent_home_double_join(h1, h2, j->>'seen')->>'state' = 'changed'), false) then bad := bad || 'a buyer plan changed since he looked is not seen; '; end if;
  j := public.agent_double_get('home', h1, h2); j2 := public.agent_home_double_join(h1, h2, j->>'seen'); n := n + 1; if not coalesce((j2->>'state' = 'joined'), false) then bad := bad || 'two homes with buyer plans are not joined: ' || coalesce((j2::text)::text, '') || '; '; end if;
  n := n + 1; if not coalesce(((select summary from public.buyer_plans where property_id = h1) = 'RB kept plan' and (select summary from public.buyer_plans where property_id = h2) = 'RB plan again' and (select count(*) from public.buyer_profiles where property_id = h2) = 1), false) then bad := bad || 'a buyer plan moved or was lost; '; end if;
  select * into r from public.area_reports where id = d1;
  n := n + 1; if not coalesce((r.property_id = h1 and r.gave = '{}'::jsonb and r.typed = '{bedrooms}' and r.subject->>'address' = '50 Rbdb Rd, Rbton' and r.status = 'sent'), false) then bad := bad || 'a home''s area report is not moved as a save would move it; '; end if;
  n := n + 1; if not coalesce((public.agent_buyers_get(h1)->'words'->0->>'text' = 'RB a young family'), false) then bad := bad || 'who they had in mind is lost from the home kept: ' || coalesce(((public.agent_buyers_get(h1)->'words')::text)::text, '') || '; '; end if;
  -- the goal: its report and "Prospective seller"
  n := n + 1; if not coalesce(((select prospective_seller_at from public.leads where id = g1) is not null and (select prospective_seller_at from public.leads where id = g2) is null), false) then bad := bad || 'the test has no prospective seller; '; end if;
  j := public.agent_double_get('goal', g2, g1); j2 := (case when j->'a'->>'id' = g2::text then j->'a' else j->'b' end)->'keep';
  n := n + 1; if not coalesce((j2->'moves' @> '["1 area report"]'), false) then bad := bad || 'an area report is not said for a goal: ' || coalesce((j2::text)::text, '') || '; '; end if;
  j2 := public.agent_goal_double_join(g2, g1, j->>'seen');
  n := n + 1; if not coalesce((j2->>'state' = 'joined' and (select lead_id from public.area_reports where id = d1) = g2 and (select prospective_seller_at from public.leads where id = g2) = r.sent_at and (select prospective_seller_at from public.leads where id = g1) is null), false) then bad := bad || 'a goal''s area report, or its standing, does not move: ' || coalesce((j2::text)::text, '') || '; '; end if;
  -- and Tim can still work it from where it landed
  j := public.agent_area_report_sent(d1, 'text', false);
  n := n + 1; if not coalesce(((select status from public.area_reports where id = d1) = 'ready' and (select prospective_seller_at from public.leads where id = g2) is null), false) then bad := bad || 'a moved report cannot be taken back as not sent: ' || coalesce((j::text)::text, '') || '; '; end if;
  n := n + 1; if not coalesce(((select last_contacted_at from public.crm_contacts where id = c4) = now() - interval '20 days'), false) then bad := bad || 'taking a send back after a join loses the last contact; '; end if;
  -- who they had in mind, written under a person on both files, a person who moves, and a First visit: seen on the home kept each time
  insert into public.properties (address) values ('60 Rbdb Road, Rbton') returning id into h3; insert into public.properties (address) values ('60 Rbdb Rd, Rbton') returning id into h4;
  insert into public.property_people (property_id, position, legal_name, email, role, source) values (h3, 1, 'Jo Rbdb', 'rb-db-jo@example.com', 'owner', 'agent') returning id into pp;
  insert into public.property_people (property_id, position, legal_name, email, role, source) values (h4, 1, 'Jo Rbdb', 'rb-db-jo@example.com', 'owner', 'agent') returning id into pp2;
  insert into public.property_people (property_id, position, legal_name, email, role, source) values (h4, 2, 'Lee Rbdb', '', 'contact', 'agent') returning id into pp3;
  v1 := gen_random_uuid(); v2 := gen_random_uuid(); insert into public.first_visits (id, property_id, started_from, created_by) values (v1, h3, 'address', 'rb-db-agent@example.com'), (v2, h4, 'address', 'rb-db-agent@example.com');
  insert into public.first_visit_people (id, first_visit_id, property_person_id) values (gen_random_uuid(), v2, pp3);
  perform public.agent_buyers_words(h4, pp2, 'RB for Jo'); perform public.agent_buyers_words(h4, pp3, 'RB for Lee'); perform public.agent_buyers_words(h4, null, 'RB for the home');
  n := n + 1; if not coalesce(((select count(distinct source_ref) from public.qa_answers where property_id = h4 and question_key = 'wd_in_mind' and source_ref not in (h4, pp3)) = 3), false) then bad := bad || 'the test''s words are not where 085 keeps them; '; end if;
  j := public.agent_double_get('home', h3, h4); j2 := public.agent_home_double_join(h3, h4, j->>'seen');
  select string_agg((e->>'text') || case when e->>'person' = pp::text then '=Jo' when e->>'person' = pp3::text then '=Lee' when e->>'person' is null then '=home' else '=?' end, ', ' order by e->>'text') into x from jsonb_array_elements(public.agent_buyers_get(h3)->'words') e;
  n := n + 1; if not coalesce((j2->>'state' = 'joined' and x = 'RB for Jo=Jo, RB for Lee=Lee, RB for the home=home'), false) then bad := bad || 'who they had in mind, after a join: ' || coalesce((coalesce(x, 'nothing'))::text, '') || '; '; end if;

  -- both had a call, then a report sent: joined, then both sends taken back, the later call is the last contact again
  insert into public.crm_contacts (display_name, last_contacted_at) values ('Ash Rbdb', now() - interval '2 days') returning id into c4; insert into public.crm_contacts (display_name, last_contacted_at) values ('Ash Rbdb', now() - interval '5 days') returning id into u;
  insert into public.crm_contact_methods (contact_id, kind, value) values (c4, 'mobile', '021 000 0952'), (u, 'mobile', '021 000 0952');
  insert into public.area_reports (kind, own_listing, contact_id, started_from, status, slug, token_hash, sent_at, sent_how, sent_prev) values
    ('buyer', false, c4, 'person', 'sent', 'rbton', repeat('01', 32), now() - interval '2 days', 'text', now() - interval '10 days') returning id into d1;
  insert into public.area_reports (kind, own_listing, contact_id, started_from, status, slug, token_hash, sent_at, sent_how, sent_prev) values
    ('buyer', false, u, 'person', 'sent', 'rbton', repeat('02', 32), now() - interval '5 days', 'text', now() - interval '30 days') returning id into d2;
  j := public.agent_double_get('person', c4, u); j2 := public.agent_person_double_join(c4, u, j->>'seen'); perform public.agent_area_report_sent(d1, 'text', false); perform public.agent_area_report_sent(d2, 'text', false);
  n := n + 1; if not coalesce((j2->>'state' = 'joined' and (select last_contacted_at from public.crm_contacts where id = c4) = now() - interval '10 days'), false) then bad := bad || 'two sends taken back after a join lose the later call: ' || coalesce(((select last_contacted_at from public.crm_contacts where id = c4)::text)::text, '') || '; '; end if;
  -- older words beneath newer ones, for one person: the newer are the ones shown
  insert into public.properties (address) values ('70 Rbdb Road, Rbton') returning id into h3; insert into public.properties (address) values ('70 Rbdb Rd, Rbton') returning id into h4;
  insert into public.property_people (property_id, position, legal_name, email, role, source) values (h4, 1, 'Max Rbdb', 'rb-db-max@example.com', 'owner', 'agent') returning id into pp;
  insert into public.qa_answers (question_key, property_id, value, source, source_ref, by_vendor, answered_at) values ('wd_in_mind', h4, '"RB old words"', 'tim', pp, false, now() - interval '9 days');
  v1 := gen_random_uuid(); m1 := gen_random_uuid(); v2 := gen_random_uuid(); insert into public.first_visits (id, property_id, started_from, created_by) values (v1, h4, 'address', 'rb-db-agent@example.com'), (v2, h3, 'address', 'rb-db-agent@example.com');
  insert into public.first_visit_people (id, first_visit_id, property_person_id) values (m1, v1, pp); insert into public.qa_answers (question_key, property_id, value, source, source_ref, by_vendor, answered_at) values ('wd_in_mind', h4, '"RB new words"', 'first_visit', m1, false, now());
  j := public.agent_double_get('home', h3, h4); j2 := public.agent_home_double_join(h3, h4, j->>'seen');
  n := n + 1; if not coalesce((j2->>'state' = 'joined' and public.agent_buyers_get(h3)->'words'->0->>'text' = 'RB new words' and jsonb_array_length(public.agent_buyers_get(h3)->'words') = 1), false) then bad := bad || 'older words won: ' || coalesce(((public.agent_buyers_get(h3)->'words')::text)::text, '') || '; '; end if;

  -- joined, given newer words at its own First visit, then joined into a third home: the newer words show, and nothing clashes
  select x.id into pp2 from public.property_people x where x.property_id = h3 and x.role <> 'former'; m2 := gen_random_uuid(); insert into public.first_visit_people (id, first_visit_id, property_person_id) values (m2, v2, pp2);
  insert into public.qa_answers (question_key, property_id, value, source, source_ref, by_vendor, answered_at) values ('wd_in_mind', h3, '"RB newest words"', 'first_visit', m2, false, now() + interval '1 minute');
  insert into public.properties (address) values ('70 Rbdb Road') returning id into h5; insert into public.first_visits (id, property_id, started_from, created_by) values (gen_random_uuid(), h5, 'address', 'rb-db-agent@example.com');
  j := public.agent_double_get('home', h5, h3); j2 := public.agent_home_double_join(h5, h3, j->>'seen');
  n := n + 1; if not coalesce((j2->>'state' = 'joined' and public.agent_buyers_get(h5)->'words'->0->>'text' = 'RB newest words' and jsonb_array_length(public.agent_buyers_get(h5)->'words') = 1), false) then bad := bad || 'words after a second join: ' || coalesce((coalesce(public.agent_buyers_get(h5)->'words', '[]')::text)::text, '') || '; '; end if;
  -- three sends between two people, joined and all taken back: the first call is the last contact again
  insert into public.crm_contacts (display_name, last_contacted_at) values ('Bay Rbdb', now() - interval '1 day') returning id into c4; insert into public.crm_contacts (display_name, last_contacted_at) values ('Bay Rbdb', now() - interval '2 days') returning id into u;
  insert into public.crm_contact_methods (contact_id, kind, value) values (c4, 'mobile', '021 000 0953'), (u, 'mobile', '021 000 0953');
  insert into public.area_reports (kind, own_listing, contact_id, started_from, status, slug, token_hash, sent_at, sent_how, sent_prev) values
    ('buyer', false, c4, 'person', 'sent', 'rbton', repeat('03', 32), now() - interval '3 days', 'text', null), ('buyer', false, u, 'person', 'sent', 'rbton', repeat('04', 32), now() - interval '2 days', 'text', now() - interval '4 days'),
    ('buyer', false, c4, 'person', 'sent', 'rbton', repeat('05', 32), now() - interval '1 day', 'text', now() - interval '3 days');
  j := public.agent_double_get('person', c4, u); j2 := public.agent_person_double_join(c4, u, j->>'seen');
  foreach x in array array['05', '03', '04'] loop perform public.agent_area_report_sent((select y.id from public.area_reports y where y.token_hash = repeat(x, 32)), 'text', false); end loop;
  n := n + 1; if not coalesce((j2->>'state' = 'joined' and (select last_contacted_at from public.crm_contacts where id = c4) = now() - interval '4 days'), false) then bad := bad || 'three sends taken back after a join lose the first call: ' || coalesce((coalesce((select last_contacted_at from public.crm_contacts where id = c4)::text, 'blank'))::text, '') || '; '; end if;

  -- ═══ the whole of it: nothing sealed changed, nothing was sent ═══
  n := n + 1; if not coalesce(((select md5(concat_ws('|', (select string_agg(md5(t::text), '' order by t.id) from public.agreements t where t.status <> 'draft' and t.id <> ag), (select string_agg(md5(t::text), '' order by t.id) from public.signatures t),
    (select string_agg(md5(t::text), '' order by t.id) from public.appraisal_snapshots t), (select string_agg(md5(t::text), '' order by t.id) from public.aml_files t), (select string_agg(md5(t::text), '' order by t.id) from public.property_forms t)))) = sealed0), false) then bad := bad || 'a signed, sent or sealed row changed; '; end if;
  n := n + 1; if not coalesce(((select count(*) from public.email_log) = mail0), false) then bad := bad || 'nothing was emailed at all; '; end if;
  raise exception 'ROLLBACK %', case when bad = '' then 'all ' || n || ' checks passed' else 'PROBLEMS (' || n || ' checks): ' || bad end;
end $t$;
