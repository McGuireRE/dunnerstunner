-- 101: Contact chips: who you met, in a few taps, and "Edit these chips" (onboarding/CONTACT-CHIPS-PLAN.md). Tim, 17 December 2026,
-- 9:14pm and 9:16pm (the storyboard); 21 December 5:01pm (Buyer makes a person, never a lead); 22 December 10:09am (the chips save as
-- tags); 25 December 7:45am (build). Number provisional. Written and tested on the local stand-in only (tests/contact-chips-rollback.js,
-- tests/contact-chips-race.js); NOT applied.
--
-- GOES AFTER Pipeline views' migration: agent_person_tag(uuid, text, boolean) is made there. This file never makes or replaces it, nor
-- agent_tags, the how_met check, or anything on crm_tags and crm_contact_tags, and it stops at once if that function is not there.
--
-- Additive. Nothing is dropped but three checks put back wider, and no stored row changes:
--   tap_list_extras.hidden         new: a standard chip he has hidden is a row here with hidden true.
--   crm_communications             the channel check gains 'event'; new client_key (one touch per key), met (the chips as tapped at that
--                                  meeting), met_said (what the save had to tell him, so a repeat says the same) and met_tidied_at.
--   person_links                   the source check gains 'met' (source_id is the touch's id): how a possible match waits for his answer.
--   Replaced from their LIVE text (md5 of the live body, read 25 December 2026), only the lines marked 101 changed or added; same
--   signature, security, search_path and grants:
--     agent_tap_extra              ef016201de2ecf974e3e1b3e3795e410   adding a chip shows it again if it was hidden
--     agent_person_link_resolve    216f36692096c162cb2ba66af9f94c81   a question about someone saved from a meeting is met_person_join's; others as today
--     agent_people_cards           97fa60788cc9cbf2b260dd68ecaba519   (as 099 makes it) someone with no name says what is known, and is found by it
--     person_join_take             fe59af0a636379f81d952a000fa394bd   (099's) takes what a meeting's join writes too
--     agent_people                 fb01deb5cd01d8d5a59876ede8a9a8ec   people saved from a meeting are on People, and one with no name says what is known
--     agent_person_archive         92547bbba0fd504254236d843663a942   a meeting never stops him archiving someone
--     lead_doubts_json             429da250d8880c782112e8830530c773   (read 24 December 2026) a lead from a meeting doesn't ask about someone archived
--   New, Tim's (security definer, is_agent first, closed to PUBLIC and anon): agent_tap_hide, agent_tap_rename, agent_met_save,
--     agent_met_add, agent_met_tidy, agent_met_tidied, agent_met_doubts, agent_met_about.
--   New, internal (nobody may call them): met_no, met_name_here, met_person_join, met_carry, met_consent, met_answer,
--     met_lives_end, met_file_ended, met_owned_at, met_ended_at, met_known.
-- Review 1 (25 December 2026, onboarding/CONTACT-CHIPS-PLAN.md): anyone with no name is findable; a first name with a number that is not
-- theirs is asked about, never joined silently; "Same person" on a meeting joins all of it or nothing; nobody archived is asked about or
-- joined onto; a yes to updates is never recorded over a no; one Done clears every meeting of that person.
-- Part 2 (25 December 2026): someone met living at a home who owns it now is its owner only (met_lives_end). "Edit these chips" on
-- Comparables and the First visit needs nothing more here: agent_tap_hide and agent_tap_rename take any list.
-- Review 2 (25 December 2026): "Same person" never leaves a home with no owner (met_person_join opens the kept record's ended link again,
-- unless a property file ended it: then that stays, a "Potential seller" from the meeting alone goes, and the answer says so); a question
-- from a file about someone also met joins all of them, or is refused and stays; People names a nameless person by a home they own or live
-- in; a no to emails at an address turns a yes on the kept record into a no.
-- Review 3 (25 December 2026): an owner link that had ended opens again, by "Same person" or by a meeting, only when they were said to own the
-- home after it ended (met_owned_at, met_ended_at): the meeting's own time counts, never the time it arrived; when it can't be told it stays
-- ended, and the answer says so. A no to emails always comes across (083's person_carry_no, kept as it is). A link a
-- property file holds is opened with nothing to undo. "Potential seller" stays when either record owns another home now.
-- Refitted (26 December 2026) on 083, 092, 097 and 099: agent_person_link_resolve and agent_person_archive are 099's text with the lines marked 101;
-- lead_person_join is no longer replaced (097's person_join_rest does the part with no lead); two people joined by the check for doubles (097)
-- answer each link by the plain way. No new table, so 097's double_known needs no line.
-- Review 4 (26 December 2026, of the join): someone he met stays on People when the file at that address is removed; a tile says a home they own
-- once; a lead he was only told about never reads as in touch (lead_tile_json, 099's text); a question about someone with no name says so.
-- Nothing here sends anything, and nothing goes to LockedOn or ActivePipe. No trigger, guard or policy on signed records is touched.
--
-- Locks (as 072): rows of a person already on record are taken without waiting (contact_take: 8 tries, about 2.4 s, then "Busy, try
-- again" with nothing kept), because Tim's own taps take people, links and leads in opposite orders. Two sends of one key wait on the
-- key's own lock, so the second sees the first. Proof: tests/contact-chips-race.js.

do $guard$
declare r record;
begin
  if to_regprocedure('public.agent_person_tag(uuid,text,boolean)') is null then
    raise exception 'STOPPED: agent_person_tag is not here. Pipeline views goes live first';
  end if;
  for r in select * from (values ('agent_tap_extra', 'ef016201de2ecf974e3e1b3e3795e410'), ('agent_person_link_resolve', '216f36692096c162cb2ba66af9f94c81'),
      ('agent_people_cards', '97fa60788cc9cbf2b260dd68ecaba519'), ('agent_people', 'fb01deb5cd01d8d5a59876ede8a9a8ec'), ('agent_person_archive', '92547bbba0fd504254236d843663a942'),
      ('lead_doubts_json', '429da250d8880c782112e8830530c773'), ('person_join_take', 'fe59af0a636379f81d952a000fa394bd'),
      ('lead_tile_json', 'c10e752a4ee1665b6c02582c64432828'), ('lead_possible_same', '9e37938ed264efc077f4cf65725431e7')) v(fn, was) loop
    if (select md5(p.prosrc) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = r.fn) is distinct from r.was then
      raise exception 'STOPPED: % is not the function 101 was written from. Read it again and put 101''s marked lines into it', r.fn;
    end if;
  end loop;
end $guard$;

-- ── 1. Editing the chips ─────────────────────────────────────────────────────────────────────────────────────────────────────
alter table public.tap_list_extras add column hidden boolean not null default false;

CREATE OR REPLACE FUNCTION public.agent_tap_extra(p_list text, p_item text, p_on boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare it text := trim(regexp_replace(coalesce(p_item, ''), '\s+', ' ', 'g')); r public.tap_list_extras;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p_list, '') !~ '^[a-z][a-z_]{1,40}$' then raise exception 'Not a list'; end if;
  if length(it) < 1 or length(it) > 80 then raise exception 'Add up to 80 characters'; end if;
  if coalesce(p_on, true) then
    insert into public.tap_list_extras as x (list, item, created_by) values (p_list, it, coalesce(auth.jwt()->>'email', 'agent'))
    on conflict (list, lower(trim(item))) do update set archived_at = null, hidden = false returning * into r;   -- 101: and shown again if it was hidden
  else
    update public.tap_list_extras set archived_at = coalesce(archived_at, now()) where list = p_list and lower(trim(item)) = lower(it) returning * into r;
  end if;
  return to_jsonb(r);
end $function$;

-- hide a standard chip, or show it again. The four "who" chips decide what a meeting saves, so they are never hidden.
create function public.agent_tap_hide(p_list text, p_item text, p_on boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare it text := trim(regexp_replace(coalesce(p_item, ''), '\s+', ' ', 'g')); r public.tap_list_extras;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p_list, '') !~ '^[a-z][a-z_]{1,40}$' then raise exception 'Not a list'; end if;
  if length(it) < 1 or length(it) > 80 then raise exception 'Choose a chip'; end if;
  if coalesce(p_on, true) then
    if p_list = 'met_who' and lower(it) in ('might sell', 'buyer', 'neighbour', 'just met') then raise exception 'This chip decides where the person is saved, so it stays'; end if;
    insert into public.tap_list_extras as x (list, item, created_by, hidden) values (p_list, it, coalesce(auth.jwt()->>'email', 'agent'), true)
    on conflict (list, lower(trim(item))) do update set hidden = true, archived_at = null returning * into r;
  else
    -- shown again: the row is set aside, so it never reads as a chip of his own
    update public.tap_list_extras set hidden = false, archived_at = coalesce(archived_at, now()) where list = p_list and lower(trim(item)) = lower(it) and hidden returning * into r;
  end if;
  return coalesce(to_jsonb(r), '{}'::jsonb);
end $$;

-- rename one of his own chips: the old name is set aside and the new one added (or brought back), in one step. Nothing is deleted, and
-- people and homes already marked keep the words he tapped.
create function public.agent_tap_rename(p_list text, p_from text, p_to text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare a text := trim(regexp_replace(coalesce(p_from, ''), '\s+', ' ', 'g')); b text := trim(regexp_replace(coalesce(p_to, ''), '\s+', ' ', 'g'));
  o public.tap_list_extras; n public.tap_list_extras;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p_list, '') !~ '^[a-z][a-z_]{1,40}$' then raise exception 'Not a list'; end if;
  if length(b) < 1 or length(b) > 80 then raise exception 'Add up to 80 characters'; end if;
  perform 1 from public.tap_list_extras where list = p_list and lower(trim(item)) in (lower(a), lower(b)) order by id for update;
  select * into o from public.tap_list_extras where list = p_list and lower(trim(item)) = lower(a);
  if o.id is null or o.archived_at is not null or o.hidden then raise exception 'Only a chip of your own can be renamed'; end if;
  if lower(a) = lower(b) then   -- only its capitals changed: the same chip
    update public.tap_list_extras set item = b where id = o.id returning * into n; return to_jsonb(n);
  end if;
  select * into n from public.tap_list_extras where list = p_list and lower(trim(item)) = lower(b);
  if n.id is not null and n.hidden then raise exception 'That is a standard chip you have hidden. Tap "Show again" on it instead'; end if;
  if n.id is not null and n.archived_at is null then raise exception 'You already have that chip'; end if;
  update public.tap_list_extras set archived_at = now() where id = o.id;
  insert into public.tap_list_extras as x (list, item, created_by) values (p_list, b, coalesce(auth.jwt()->>'email', 'agent'))
  on conflict (list, lower(trim(item))) do update set archived_at = null, item = excluded.item returning * into n;
  return to_jsonb(n);
end $$;

-- ── 2. The touch keeps the meeting ───────────────────────────────────────────────────────────────────────────────────────────
alter table public.crm_communications drop constraint crm_communications_channel_check;
alter table public.crm_communications add constraint crm_communications_channel_check
  check (channel in ('email', 'sms', 'call', 'meeting', 'note', 'letter', 'open_home', 'other', 'door_knock', 'direct_message', 'sighting', 'event'));
alter table public.crm_communications add column client_key text, add column met jsonb, add column met_said jsonb, add column met_tidied_at timestamptz;
alter table public.crm_communications add constraint crm_communications_client_key_check check (client_key is null or client_key ~ '^[A-Za-z0-9_-]{8,64}$');
alter table public.crm_communications add constraint crm_communications_met_check check ((met is null or jsonb_typeof(met) = 'object') and (met_said is null or jsonb_typeof(met_said) = 'object'));
create unique index crm_communications_client_key on public.crm_communications (client_key) where client_key is not null;
create index crm_communications_met on public.crm_communications (occurred_at desc) where met is not null;

-- ── 3. A possible match waits as "Same person?" ──────────────────────────────────────────────────────────────────────────────
alter table public.person_links drop constraint person_links_source_check;
alter table public.person_links add constraint person_links_source_check
  check (source in ('property_people', 'agreement_people', 'prelisting', 'offer_signer', 'lawyer_link', 'ql_listing', 'ql_seller_lead', 'lead', 'lead_person', 'named_share', 'met'));

-- a no to emails, on one record: opted out, marked do not contact, or any way to reach them ticked opted out (report_public_more's rule)
create function public.met_no(p_contact uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.crm_contacts c where c.id = p_contact and (c.marketing_consent = 'opted_out' or c.status = 'do_not_contact'
    or exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.opted_out_at is not null)));
$$;

-- whoever owns a home is not also "living there": the link a meeting made is ended (kept, never deleted). Only where they own it now
create function public.met_lives_end(p_contact uuid) returns void
language sql security definer set search_path = public as $$
  update public.crm_property_links o set is_current = false, ended_on = coalesce(o.ended_on, (now() at time zone 'Pacific/Auckland')::date)
   where o.contact_id = p_contact and o.role = 'occupier' and o.source = 'met' and o.is_current
     and exists (select 1 from public.crm_property_links w where w.contact_id = o.contact_id and w.property_id = o.property_id and w.role = 'owner' and w.is_current);
$$;

-- a property file says they no longer own this home: their ended owner link came from a file (a file's links are ended only by the file, never
-- by Tim or a lead), or he or a lead made it and the file lists them as a former owner. Tim's own and a lead's ended links are neither
create function public.met_file_ended(p_contact uuid, p_property uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.crm_property_links x where x.contact_id = p_contact and x.property_id = p_property and x.role = 'owner' and not x.is_current
    and (x.source in ('property_people', 'agreement_people', 'prelisting', 'offer_signer', 'lawyer_link', 'ql_listing', 'ql_seller_lead')
      or exists (select 1 from public.person_links f join public.property_people pp on pp.id = f.source_id where f.source = 'property_people' and f.contact_id = x.contact_id and pp.property_id = x.property_id and pp.role = 'former')));
$$;

-- when they were last said to own this home, for the newer of two records: the time of the meeting itself (never when it arrived), of what Tim
-- typed on their page, or of the lead (one from quick capture). A change a meeting or a join wrote is left out: it is dated the day it was
-- saved, and its copies say what it came from. Records joined into this one count, because what Tim typed there stayed on their history.
-- With none of those, the earliest the link was made: never later than the truth
create function public.met_owned_at(p_contact uuid, p_property uuid) returns timestamptz
language sql stable security definer set search_path = public as $$
  with recursive fam(id) as (select p_contact union select c.id from public.crm_contacts c join fam f on c.custom->>'joined_to' = f.id::text),
  said as (
    select m.occurred_at as at from public.crm_communications m join public.crm_communication_links x on x.communication_id = m.id
     where x.contact_id in (select id from fam) and x.property_id = p_property and (m.met->>'owns' = 'true' or lower(m.met->>'who') = 'might sell')
    union all
    select h.at from public.crm_contact_changes h where h.contact_id in (select id from fam) and h.what in ('owns_add', 'owns_remove') and h.copies = '[]'::jsonb
       and h.after->>'property_id' = p_property::text and h.after->>'role' = 'owner' and h.after->>'is_current' = 'true'
    union all
    select l.created_at from public.leads l where l.property_id = p_property and l.kind = 'seller' and (l.contact_id in (select id from fam) or exists (select 1 from public.lead_people y where y.lead_id = l.id and y.contact_id in (select id from fam)))
       and not exists (select 1 from public.crm_communication_links x join public.crm_communications m on m.id = x.communication_id where x.lead_id = l.id and m.met is not null))
  select coalesce((select max(at) from said), (select min(w.created_at) from public.crm_property_links w where w.contact_id in (select id from fam) and w.property_id = p_property and w.role = 'owner'));
$$;

-- when an owner link ended: the exact time Tim ended it, from their history; for a lead's (no history), or one ended with no line there, the
-- last time the row changed, which is never earlier than when it ended. A day still to come, when he noted a sale ahead, counts as that day
create function public.met_ended_at(p_link uuid) returns timestamptz
language sql stable security definer set search_path = public as $$
  select greatest(coalesce((select case when h.after->>'is_current' = 'false' and k.source is distinct from 'lead' then h.at end from public.crm_contact_changes h
      where h.contact_id = k.contact_id and h.target = k.id and h.what in ('owns_add', 'owns_remove') order by h.at desc limit 1), k.updated_at), k.ended_on::timestamp at time zone 'Pacific/Auckland')
    from public.crm_property_links k where k.id = p_link and not k.is_current;
$$;

-- how they met and their yes or no to emails, from a record being joined to the one Tim already had, before it is archived. Only what is
-- missing there: how they met when it has none; a yes only when it was never asked and nothing on it says no. A no always, in each way
-- it can be marked: it is never lost by joining two records. A no at an email address, or do not contact, that comes across to a record
-- whose own answer was yes makes that answer no (review 2), so "Emails from you" never says yes beside it.
create function public.met_carry(p_dup uuid, p_target uuid) returns void
language plpgsql security definer set search_path = public as $$
declare d public.crm_contacts; t public.crm_contacts;
begin
  select * into d from public.crm_contacts where id = p_dup; select * into t from public.crm_contacts where id = p_target;
  if d.id is null or t.id is null or d.id = t.id then return; end if;
  if t.how_met is null and d.how_met is not null then
    perform public.agent_contact_save(t.id, jsonb_build_object('how_met', jsonb_build_object('how', d.how_met, 'on', coalesce(d.met_on::text, ''), 'note', coalesce(d.how_met_note, ''))));
  end if;
  perform public.person_carry_no(d.id, t.id);   -- 083's own, the one rule for a no
  select * into t from public.crm_contacts where id = p_target;
  if d.marketing_consent = 'opted_in' and t.marketing_consent = 'unknown' and not public.met_no(t.id) then
    perform public.agent_contact_save(t.id, jsonb_build_object('consent', jsonb_build_object('state', 'opted_in', 'how', coalesce(d.consent_source, ''),
      'on', coalesce((d.consent_at at time zone 'Pacific/Auckland')::date::text, ''))));
  end if;
  if d.last_contacted_at is not null then update public.crm_contacts set last_contacted_at = greatest(coalesce(last_contacted_at, d.last_contacted_at), d.last_contacted_at) where id = t.id; end if;
end $$;

-- "Same person" about someone saved from a meeting: every row the join moves is taken with all the others, at once or not at all, in 099's one
-- place for it (person_join_take). 099's text, with the block marked 101 added.
create or replace function public.person_join_take(p_link uuid) returns void language plpgsql set search_path = public as $$
declare l public.person_links; who uuid[]; them uuid[]; pps uuid[]; pls uuid[]; pid uuid; nm text;
begin
  for i in 1 .. 8 loop
    begin
      select * into l from public.person_links where id = p_link for update nowait;
      if l.id is null or l.doubt is null or l.doubt_contact_id is null then return; end if;   -- nothing to join: agent_person_link_resolve says why
      who := array[l.contact_id, l.doubt_contact_id]; them := '{}'; pid := null; nm := null;
      perform 1 from public.crm_contacts where id = any (who) for update nowait;
      -- their links, and the open questions that name the newer one (083 answers those, or has them name the one kept)
      perform 1 from public.person_links where contact_id = any (who) or (doubt_contact_id = l.contact_id and doubt is not null) for update nowait;
      perform 1 from public.crm_contact_methods where contact_id = any (who) for update nowait;
      perform 1 from public.crm_property_links where contact_id = any (who) for no key update nowait;
      perform 1 from public.crm_profiles where contact_id = any (who) for no key update nowait;
      perform 1 from public.qa_answers where contact_id = any (who) for no key update nowait;
      -- the places the links are to (agent_lead_use_record holds a place, then its links), and the picture picked for the newer one
      perform 1 from public.properties where id = l.property_id or id in (select x.property_id from public.crm_property_links x where x.contact_id = l.contact_id) for key share nowait;
      perform 1 from public.property_documents d where d.id = (select c.card_doc_id from public.crm_contacts c where c.id = l.contact_id) for key share nowait;
      -- the newer one's own rows on files and Questions before we meet: person_carry_no (083) takes them for the archive, by contact_take (072)
      pps := array(select x.source_id from public.person_links x where x.contact_id = l.contact_id and x.source = 'property_people');
      pls := array(select x.source_id from public.person_links x where x.contact_id = l.contact_id and x.source = 'prelisting');
      perform 1 from public.prelistings where id = any (pls) for no key update nowait;
      perform 1 from public.properties where id in (select pl.property_id from public.prelistings pl where pl.id = any (pls)) for no key update nowait;
      -- the row the question is about, and for an agreement the file's rows its save writes too (agreement_person_after)
      if l.source = 'agreement_people' then
        perform 1 from public.agreement_people where id = l.source_id for no key update nowait;
        select a.property_id, y.legal_name into pid, nm from public.agreement_people y join public.agreements a on a.id = y.agreement_id where y.id = l.source_id;
        pps := pps || array(select x.id from public.property_people x where x.property_id = pid);
        perform 1 from public.property_timelines where property_id = pid and closed_at is null for no key update nowait;   -- 098's campaign_person_off notes there when that save gives a row on the file another name
      elsif l.source = 'ql_listing' then perform 1 from public.ql_listings where id = l.source_id for no key update nowait;
      elsif l.source in ('lead', 'lead_person') then
        -- lead_person_join: this lead and any other either is on or told Tim about, and what goes with the duplicate
        perform 1 from public.leads x where x.contact_id = any (who) or x.told_by_contact_id = any (who) or (l.source = 'lead' and x.id = l.source_id)
          or x.id in (select y.lead_id from public.lead_people y where y.contact_id = any (who) or y.id = l.source_id) for no key update nowait;
        perform 1 from public.lead_people where contact_id = any (who) or id = l.source_id for update nowait;
        perform 1 from public.crm_relationships where from_contact_id = any (who) or to_contact_id = any (who) for no key update nowait;
        perform 1 from public.crm_tasks where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.crm_communication_links where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.property_documents where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.area_reports where contact_id = l.contact_id for no key update nowait;   -- 086's, moved by 097's person_join_rest
      end if;
      if l.source = 'met' or exists (select 1 from public.crm_communication_links x join public.crm_communications m on m.id = x.communication_id where x.contact_id = l.contact_id and m.met is not null) then   -- 101: from here to its end, what met_person_join writes, wherever the question came from
        perform 1 from public.leads x where x.contact_id = l.contact_id or x.told_by_contact_id = l.contact_id or x.id in (select y.lead_id from public.lead_people y where y.contact_id = l.contact_id) for no key update nowait;
        perform 1 from public.lead_people where lead_id in (select y.lead_id from public.lead_people y where y.contact_id = l.contact_id) for update nowait;
        perform 1 from public.crm_relationships where from_contact_id = any (who) or to_contact_id = any (who) for no key update nowait;
        perform 1 from public.crm_tasks where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.crm_communication_links where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.property_documents where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.area_reports where contact_id = l.contact_id for no key update nowait;
        -- whoever their goals are connected with (lead_stamp_connected writes that person)
        perform 1 from public.crm_contacts where id in (select x.contact_id from public.leads x where x.contact_id is not null and x.id in (select y.lead_id from public.lead_people y where y.contact_id = l.contact_id)) for update nowait;
      end if;   -- 101
      perform 1 from public.property_people where id = any (pps) for no key update nowait;
      perform 1 from public.person_links where source = 'property_people' and source_id = any (pps) for update nowait;
      -- an agreement: whoever the file's rows are linked to, and their links to places (merge_property_person saves the file's row, and
      -- person_link_pp then writes its person: their names, a number, their link to the place). A goal: whoever it is connected with, who may be
      -- neither of the two (lead_stamp_connected writes the day they became a contact)
      if l.source in ('agreement_people', 'lead', 'lead_person') then
        if l.source = 'agreement_people' then them := array(select x.contact_id from public.person_links x where x.source = 'property_people' and x.source_id = any (pps) union select x.contact_id from public.property_people x where x.id = any (pps) and x.contact_id is not null);
        else them := array(select x.contact_id from public.leads x where x.contact_id is not null and x.id = case when l.source = 'lead' then l.source_id else (select y.lead_id from public.lead_people y where y.id = l.source_id) end); end if;
        perform 1 from public.crm_contacts where id = any (them) for update nowait;
        perform 1 from public.crm_property_links where contact_id = any (them) for no key update nowait;
      end if;
      -- person_find's own lock for each email of theirs (and for an agreement the emails on its rows, and its name): someone being found by it
      -- now is linked first, or is found after the join
      if exists (select 1 from (select pg_try_advisory_xact_lock(hashtext('lw0-person:' || k.v)) as got from (
              select m.value_norm as v from public.crm_contact_methods m where m.contact_id = any (who || them) and m.kind = 'email'
              union select lower(trim(y.email)) from public.agreement_people y where l.source = 'agreement_people' and y.id = l.source_id and trim(coalesce(y.email, '')) <> ''
              union select lower(trim(x.email)) from public.property_people x where x.id = any (pps) and trim(coalesce(x.email, '')) <> ''
              union select pid::text || ':' || public.norm_name(nm) where pid is not null and trim(coalesce(nm, '')) <> '') k offset 0) q where not q.got) then
        raise exception using errcode = 'lock_not_available', message = 'An email is busy';
      end if;
      return;
    exception when lock_not_available then
      if i = 8 then raise exception 'Busy, try again'; end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
end $$;

-- the join itself: every meeting saved on the newer record, where they live, and every lead they are on go to the person Tim already had,
-- each lead by lead_person_join (the one join), which brings the rest across once nothing else names the newer record: tags, notes, touches,
-- places they own, wants, files. A question of theirs about somebody else goes too, and still waits. All of it or nothing: when something
-- has to stay on the newer record (a property file, an agreement, an AML file) it stops, says why, and the whole answer is undone.
-- p_file: the question itself (its person_links row) when it came from a file, whose row has moved already, so what is left here is another one.
-- A home the newer record owns now is theirs on the kept one too, even where that link had ended (Tim marked it no longer owned, or its lead
-- went to someone else), when they were said to own it after that (review 3). A link a property file ended stays ended, and so does one ended
-- since they were said to own it (the home sold in between), or where it can't be told. A home the file's own question says they own is the
-- file's: always open, with nothing to undo.
-- Answers what Tim is told: file_ended and ended_since (those homes), tag_off (their "Potential seller", which only meetings about those homes
-- gave them, was not carried across: only when they own no other home now) and emails_no (their yes to emails became a no).
create function public.met_person_join(p_dup uuid, p_target uuid, p_file uuid default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare lid uuid; src text; pid uuid; own public.crm_property_links[]; shut public.crm_property_links[]; h public.crm_property_links; k public.crm_property_links; fl public.person_links;
  ob jsonb; ended text[] := '{}'; since text[] := '{}'; byfile uuid[]; addr text; tg boolean := false; yes boolean; files text[] := array['property_people', 'agreement_people', 'prelisting', 'offer_signer', 'lawyer_link', 'ql_listing', 'ql_seller_lead'];
begin
  if p_dup is null or p_target is null or p_dup = p_target then return '{}'::jsonb; end if;
  select case when id = p_target then 'The record you already had' else 'The newer record' end into src from public.crm_contacts where id in (p_dup, p_target) and archived_at is not null order by (id = p_target) desc limit 1;
  if src is not null then raise exception '% is archived, so the two can''t be joined. Nothing has changed. Bring them back from the foot of People first', src; end if;
  select x.source into src from public.person_links x where x.contact_id = p_dup and x.source not in ('met', 'lead', 'lead_person') order by x.created_at limit 1;
  if src is null and exists (select 1 from public.property_people x where x.contact_id = p_dup) then src := 'property_people'; end if;
  if src is null and exists (select 1 from public.aml_files x where x.contact_id = p_dup) then src := 'aml'; end if;
  if src is not null then raise exception 'The newer record %, so the two can''t be joined. Nothing has changed, and the question stays',
    case when p_file is not null and src not in ('lawyer_link', 'aml') then 'is also ' when src <> 'aml' then 'is ' else '' end || case src when 'property_people' then 'on a property file' when 'agreement_people' then 'on an agreement'
      when 'offer_signer' then 'on an offer' when 'prelisting' then 'on a Questions before we meet' when 'lawyer_link' then 'a lawyer on a file' when 'named_share' then 'someone an appraisal was shared with' when 'aml' then 'has an AML file' else 'on The Quiet List' end; end if;
  -- the homes the newer record owns now, and which of them the kept one no longer does (a property file says so, or it was ended since they were
  -- said to own it here): read before anything moves
  select * into fl from public.person_links x where x.id = p_file and x.role = 'owner';
  own := array(select x from public.crm_property_links x where x.contact_id = p_dup and x.role = 'owner' and x.is_current order by x.created_at, x.id);
  shut := array(select x from public.crm_property_links x where x.contact_id = p_target and x.role = 'owner' and not x.is_current
    and exists (select 1 from unnest(own) y where y.property_id = x.property_id and not coalesce(y.source, '') = any (files)) and x.property_id is distinct from fl.property_id
    and (public.met_file_ended(p_target, x.property_id) or not coalesce(public.met_owned_at(p_dup, x.property_id) > public.met_ended_at(x.id), false)));
  byfile := array(select y.property_id from unnest(shut) y where public.met_file_ended(p_target, y.property_id));
  select c.marketing_consent = 'opted_in' into yes from public.crm_contacts c where c.id = p_target;
  if cardinality(shut) > 0 then
    -- "Potential seller" is left behind when the kept record hasn't got it, no meeting of theirs was about any other home, neither record owns
    -- another home now, and it isn't older than those meetings (one Tim added by hand first)
    tg := exists (select 1 from public.crm_contact_tags ct join public.crm_tags g on g.id = ct.tag_id where ct.contact_id = p_dup and lower(btrim(g.name)) = 'potential seller' and ct.created_at >=
          (select min(m.created_at) from public.crm_communications m join public.crm_communication_links x on x.communication_id = m.id where x.contact_id = p_dup and m.met_said->>'potential_seller' = 'true'))
      and not exists (select 1 from public.crm_contact_tags ct join public.crm_tags g on g.id = ct.tag_id where ct.contact_id = p_target and lower(btrim(g.name)) = 'potential seller')
      and not exists (select 1 from public.crm_communications m join public.crm_communication_links x on x.communication_id = m.id where x.contact_id = p_dup and m.met_said->>'potential_seller' = 'true'
        and not exists (select 1 from unnest(shut) y where y.property_id = x.property_id))
      and not exists (select 1 from public.crm_property_links o where o.contact_id in (p_dup, p_target) and o.role = 'owner' and o.is_current and not exists (select 1 from unnest(shut) y where y.property_id = o.property_id));
    if tg then perform public.agent_person_tag(p_dup, 'Potential seller', false); end if;
  end if;
  update public.person_links set contact_id = p_target, updated_at = now() where source = 'met' and contact_id = p_dup;
  for pid in select o.property_id from public.crm_property_links o where o.contact_id = p_dup and o.role = 'occupier' and o.is_current and o.source = 'met' loop
    if not exists (select 1 from public.crm_property_links o where o.contact_id = p_target and o.property_id = pid and o.role = 'owner' and o.is_current) then
      insert into public.crm_property_links as x (contact_id, property_id, role, is_current, source) values (p_target, pid, 'occupier', true, 'met')
      on conflict (contact_id, property_id, role) do update set is_current = case when x.source = 'met' then true else x.is_current end, ended_on = case when x.source = 'met' then null else x.ended_on end;
    end if;
  end loop;
  update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, (now() at time zone 'Pacific/Auckland')::date) where contact_id = p_dup and role = 'occupier' and source = 'met' and is_current;
  for lid in select y.id from public.leads y where y.contact_id = p_dup or y.id in (select x.lead_id from public.lead_people x where x.contact_id = p_dup) order by y.created_at, y.id loop
    perform public.lead_person_join(lid, p_dup, p_target);
  end loop;
  -- with no lead (or none left to do it) the rest comes across here, once
  if (select custom->>'joined_to' from public.crm_contacts where id = p_dup) is distinct from p_target::text then
    if exists (select 1 from public.person_links x where x.contact_id = p_dup) or exists (select 1 from public.aml_files x where x.contact_id = p_dup) then
      raise exception 'Something still names the newer record, so the two can''t be joined. Nothing has changed, and the question stays'; end if;
    perform public.person_join_rest(null, p_dup, p_target);   -- 097's: everything a person has that isn't one goal's
  end if;
  foreach h in array own loop
    select * into k from unnest(shut) y where y.property_id = h.property_id;
    if k.id is not null then   -- it stays ended, as it was (a lead's own join may have opened it above), and the answer says so
      update public.crm_property_links set is_current = false, ended_on = k.ended_on where id = k.id and is_current;
      addr := coalesce((select nullif(btrim(p.address), '') from public.properties p where p.id = h.property_id), 'that home');
      if h.property_id = any (byfile) then ended := ended || addr; else since := since || addr; end if;
      continue;
    end if;
    select * into k from public.crm_property_links x where x.contact_id = p_target and x.property_id = h.property_id and x.role = 'owner';
    if k.id is null then
      insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, notes, source) values (p_target, h.property_id, 'owner', true, h.started_on, h.notes, h.source);
    elsif not k.is_current then
      -- a lead's old link becomes the one Tim was told about, so it is his to change and never reads as being on that lead again
      ob := public.contact_own_state(k.id);
      update public.crm_property_links set is_current = true, ended_on = null, notes = coalesce(notes, h.notes), source = case when source = 'lead' and h.source = 'relab_tim' then h.source else source end where id = k.id;
      -- kept as a change with Undo, and which record it came from; never where a property file holds the link (review 3), or Undo would end it
      if not (coalesce(k.source, '') = any (files) or coalesce(h.source, '') = any (files) or h.property_id is not distinct from fl.property_id) then
        perform public.contact_change_put(p_target, 'owns_add', k.id, 'What they own changed: ' || public.contact_lbl((select p.address from public.properties p where p.id = h.property_id)), ob, public.contact_own_state(k.id),
          jsonb_build_array(jsonb_build_object('table', 'crm_contacts', 'id', p_dup)));
      end if;
    end if;
  end loop;
  perform public.met_lives_end(p_target);   -- living there on one record, owning it on the other: the owner
  -- the question between these two is answered; any other that asked about the newer record is 083's to point at the kept one
  update public.person_links set matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = auth.jwt()->>'email', updated_at = now()
   where contact_id = p_target and doubt is not null and doubt_contact_id in (p_dup, p_target);
  perform public.met_carry(p_dup, p_target);
  return jsonb_build_object('file_ended', to_jsonb(ended), 'ended_since', to_jsonb(since), 'tag_off', tg, 'emails_no', yes and (select c.marketing_consent = 'opted_out' from public.crm_contacts c where c.id = p_target));
end $$;

CREATE OR REPLACE FUNCTION public.agent_person_link_resolve(p_link uuid, p_same boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare l public.person_links; target uuid;
  no boolean := false;   -- 083
  mt boolean := false; said jsonb := '{}'::jsonb;   -- 101
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_same then perform pg_advisory_xact_lock(hashtext('person-same')); end if;   -- 083: one join at a time, before anything is read: two taps at once can't deadlock, and the second sees what the first did
  if p_same then perform public.person_join_take(p_link); end if;   -- 099: then everything written below, 083's takes included, at once and without waiting
  select * into l from public.person_links where id = p_link for update;
  if l.id is null then raise exception 'Not found'; end if;
  if l.doubt is null then raise exception 'Nothing to check here'; end if;
  if p_same then
    target := l.doubt_contact_id;
    if target is null then raise exception 'There is no other person to join this to'; end if;
    mt := (l.source = 'met' or exists (select 1 from public.crm_communication_links x join public.crm_communications m on m.id = x.communication_id where x.contact_id = l.contact_id and m.met is not null))   -- 101: about someone saved from a meeting, wherever the question came from: all of them is joined, or nothing is
      and (select c.custom->>'joined_to' from public.crm_contacts c where c.id = l.contact_id) is distinct from target::text;   -- 101: not from the check for doubles (097), which has joined the rest already and answers each link this way
    update public.person_links set contact_id = target, matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = auth.jwt()->>'email', updated_at = now() where id = l.id;
    insert into public.crm_contact_methods (contact_id, kind, label, value, value_norm, is_primary, opted_out_at, bounced_at, source, got, found_where, found_on)
      select target, m.kind, m.label, m.value, m.value_norm, false, m.opted_out_at, m.bounced_at, m.source, m.got, m.found_where, m.found_on from public.crm_contact_methods m where m.contact_id = l.contact_id
      on conflict (contact_id, kind, value_norm) do nothing;
    if l.source = 'property_people' then update public.property_people set contact_id = target where id = l.source_id and contact_id is not distinct from l.contact_id;
    elsif l.source = 'agreement_people' then update public.agreement_people set contact_id = target where id = l.source_id and signed_at is null and contact_id is not distinct from l.contact_id;
    elsif l.source = 'ql_listing' then update public.ql_listings set vendor_contact_id = target where id = l.source_id and vendor_contact_id is not distinct from l.contact_id;
    elsif l.source = 'prelisting' then update public.qa_answers set contact_id = target where source = 'questionnaire' and source_ref = l.source_id and contact_id is not distinct from l.contact_id;
    elsif l.source = 'ql_seller_lead' then update public.qa_answers set contact_id = target where source = 'quiet_list_seller_form' and source_ref = l.source_id and contact_id is not distinct from l.contact_id;
    elsif l.source in ('lead', 'lead_person') and not mt then perform public.lead_person_join(case when l.source = 'lead' then l.source_id else (select x.lead_id from public.lead_people x where x.id = l.source_id) end, l.contact_id, target);   -- 061, 101: not mt
    end if;
    if mt then said := public.met_person_join(l.contact_id, target, case when l.source not in ('met', 'lead', 'lead_person') then l.id end); end if;   -- 101
    if l.property_id is not null and l.role is not null   -- 101: the line below
      and not (mt and l.source in ('lead', 'lead_person') and l.role = 'owner') then   -- 101: met_person_join has done their homes, and never opens a link a file ended
      insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, source) values (target, l.property_id, l.role, true, current_date, l.source)
      on conflict (contact_id, property_id, role) do update set is_current = true, ended_on = null;
      if not exists (select 1 from public.person_links x where x.contact_id = l.contact_id and x.property_id = l.property_id and x.role = l.role) then
        update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = l.contact_id and property_id = l.property_id and role = l.role;
      end if;
    end if;
    for i in 1 .. 8 loop   -- 083: any other question naming the newer record, taken without waiting (as contact_take) before the two records are: another tap on one of them ends first, or this one says Busy
      begin perform 1 from public.person_links where doubt_contact_id = l.contact_id and doubt is not null order by id for update nowait; exit;   -- 083
      exception when lock_not_available then if i = 8 then raise exception 'Busy, try again'; end if; end;   -- 083
      perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));   -- 083
    end loop;   -- 083
    no := public.person_carry_no(l.contact_id, target);   -- 083: a no to emails comes across first, whether or not the newer one is then archived
    if not exists (select 1 from public.person_links where contact_id = l.contact_id) and not exists (select 1 from public.aml_files where contact_id = l.contact_id) then
      perform public.person_join_carry(l.contact_id, target);   -- 099: their tags, interests and picture, before their links end, whatever the question came from
      update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = l.contact_id;
      update public.crm_contacts set archived_at = now(), status = 'archived', notes = concat_ws(E'\n', notes, 'Joined to another record by Tim on ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY')) where id = l.contact_id;
      update public.person_links set matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = auth.jwt()->>'email', updated_at = now() where doubt_contact_id = l.contact_id and doubt is not null and contact_id = target and doubt not like 'This name looks like more than one person%';   -- 083: the kept one's own question about the record now archived is the same pair, so it is answered
      update public.person_links set doubt_contact_id = null, updated_at = now() where doubt_contact_id = l.contact_id and doubt is not null and contact_id = target;   -- 083: but one that asks him to split a name stays, asking about nobody else
      update public.person_links set doubt_contact_id = target, updated_at = now() where doubt_contact_id = l.contact_id and doubt is not null;   -- 083: any other question about it asks about the kept one, so a later no lands there
    end if;
  else
    update public.person_links set matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = auth.jwt()->>'email', updated_at = now() where id = l.id;
  end if;
  if mt then return (select to_jsonb(x) from public.person_links x where x.id = l.id) || jsonb_build_object('said', said || case when no then jsonb_build_object('emails_no', true) else '{}'::jsonb end); end if;   -- 101: with what the join has to tell him
  if no then return (select to_jsonb(x) from public.person_links x where x.id = l.id) || jsonb_build_object('said', jsonb_build_object('emails_no', true)); end if;   -- 083: their yes became a no, so he is told
  return (select to_jsonb(x) from public.person_links x where x.id = l.id);
end $$;

-- a might sell question lives on its lead: there too, nobody archived is asked about (the question is kept, and is asked again if they are
-- brought back). Quick capture's own questions are listed as they always were
CREATE OR REPLACE FUNCTION public.lead_doubts_json(p_lead uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('link_id', x.id, 'contact_id', x.contact_id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'doubt', x.doubt,
      'other_id', x.doubt_contact_id, 'other_name', coalesce(nullif(o.display_name, ''), o.legal_name, o.preferred_name, '')) order by x.created_at), '[]'::jsonb)
    from public.person_links x join public.crm_contacts c on c.id = x.contact_id left join public.crm_contacts o on o.id = x.doubt_contact_id
   where x.doubt is not null and ((x.source = 'lead' and x.source_id = p_lead) or (x.source = 'lead_person' and x.source_id in (select lp.id from public.lead_people lp where lp.lead_id = p_lead)))   -- 101: the line below
     and not (o.archived_at is not null and exists (select 1 from public.crm_communication_links y join public.crm_communications m on m.id = y.communication_id where y.contact_id = x.contact_id and m.met is not null));   -- 101: about someone saved from a meeting
$function$;

-- a lead he was only told about, or saw online, has not been spoken to: its tile never says he was in touch (review 4)
CREATE OR REPLACE FUNCTION public.lead_tile_json(p_lead uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('source', public.lead_source_read(l.source, l.came_from), 'signs', to_jsonb(l.signs),
      'last_touch', (select max(m.occurred_at) from public.crm_communications m where m.channel not in ('note', 'sighting') and m.direction is distinct from 'internal' /* 101 */ and m.id in (select x.communication_id from public.crm_communication_links x
          where x.lead_id = l.id or x.contact_id = any (w.ids))),
      'tasks_open', cardinality(k.ids), 'tasks_overdue', cardinality(k.late), 'task_ids', to_jsonb(k.ids), 'task_late_ids', to_jsonb(k.late),
      'tags', (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name) order by lower(t.name), t.id), '[]'::jsonb) from public.crm_tags t
          where t.id in (select x.tag_id from public.crm_contact_tags x where x.contact_id = any (w.ids))),
      'interests', (select coalesce(jsonb_agg(i || jsonb_build_object('contact_id', u) order by i->>'on' desc nulls last), '[]'::jsonb) from unnest(w.ids) u cross join lateral jsonb_array_elements(public.person_interests_json(u)) i),
      'person_card_doc_id', public.person_card_doc(l.contact_id),
      'find', lower(concat_ws(' ', l.place, (select p.address from public.properties p where p.id = l.property_id), l.came_from, l.notes, l.said, l.told_by, l.link))
        || coalesce((select ' ' || string_agg(public.person_find_text(u), ' ') from (select unnest(w.ids) u union select l.told_by_contact_id) q where u is not null), ''))
    from public.leads l
    cross join lateral (select array(select lp.contact_id from public.lead_people lp where lp.lead_id = l.id union select l.contact_id where l.contact_id is not null) ids) w
    cross join lateral (select array(select t.id from public.crm_tasks t where t.done_at is null and (t.lead_id = l.id or (t.lead_id is null and t.contact_id = any (w.ids))) order by t.id) ids,
      array(select t.id from public.crm_tasks t where t.done_at is null and (t.lead_id = l.id or (t.lead_id is null and t.contact_id = any (w.ids)))
        and (t.due_at at time zone 'Pacific/Auckland')::date < (now() at time zone 'Pacific/Auckland')::date order by t.id) late) k
   where l.id = p_lead
$function$;

-- people saved with no name are common now, so the question names them as that (review 4)
CREATE OR REPLACE FUNCTION public.lead_possible_same(p_contact uuid, OUT contact_id uuid, OUT words text)
 RETURNS record
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    if contact_id is null and o.shared is not null then contact_id := o.id; k := 'value'; words := 'Same ' || o.shared || ' as ' || case when btrim(o.nm2) = '' then 'someone with no name, already on record' when coalesce(nm, '') = '' then o.nm2 || ', already on record' else o.nm2 || ', already on record with a different name' end || '. Check whether they are the same person.'; end if;   -- 101: no name
  end loop;
end $function$;

-- with no name, what he can know them by: where, a number, how and when they met. {} for anyone with a name
create function public.met_known(p_contact uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_build_object('how', c.how_met, 'met_on', c.met_on,
      'place', coalesce((select p.address from public.crm_property_links x join public.properties p on p.id = x.property_id where x.contact_id = c.id and x.is_current and x.role in ('owner', 'occupier') and p.address <> '' and not public.property_is_removed(p.id) order by x.created_at desc limit 1),
        (select m.met->>'place' from public.crm_communication_links x join public.crm_communications m on m.id = x.communication_id where x.contact_id = c.id and m.met->>'place' <> '' order by m.occurred_at desc limit 1)),
      'number', (select m.value from public.crm_contact_methods m where m.contact_id = c.id order by (m.kind in ('mobile', 'phone')) desc, m.is_primary desc, m.created_at limit 1))
    from public.crm_contacts c where c.id = p_contact and coalesce(nullif(btrim(c.display_name), ''), nullif(btrim(c.legal_name), ''), nullif(btrim(c.preferred_name), '')) is null), '{}'::jsonb);
$$;

-- people saved from a meeting are on People, and archive as anyone does
CREATE OR REPLACE FUNCTION public.agent_people()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'legal_name', c.legal_name, 'preferred_name', c.preferred_name,
      'relationship', c.relationship, 'temperature', c.temperature)   -- 101
      || public.met_known(c.id)   -- 101: with no name, what he can know them by
      order by lower(c.display_name), c.id), '[]'::jsonb)   -- 101
    from public.crm_contacts c
   where c.archived_at is null and c.relationship <> 'lead'
     and (c.lead_source = 'lead' or exists (select 1 from public.leads l where l.contact_id = c.id)
          or exists (select 1 from public.crm_property_links x where x.contact_id = c.id and x.source = 'lead')   -- 101
          or exists (select 1 from public.person_links x where x.contact_id = c.id and x.source = 'met'))   -- 101: saved from a meeting
     and not (not exists (select 1 from public.crm_communication_links y join public.crm_communications m on m.id = y.communication_id where y.contact_id = c.id and m.met is not null)   -- 101: someone he met stays when the file at that address is removed, a Might sell too
              and exists (select 1 from public.person_links x where x.contact_id = c.id)
              and not exists (select 1 from public.person_links x where x.contact_id = c.id and (x.property_id is null or not public.property_is_removed(x.property_id)))));
end $function$;

create or replace function public.agent_people_cards() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'relationship', c.relationship,
      'how_met', c.how_met, 'created_at', c.created_at, 'temperature', c.temperature, 'tags', public.person_tags_json(c.id), 'interests', public.person_interests_json(c.id), 'card_doc_id', public.person_card_doc(c.id),
      'homes', h.j, 'leads', g.j, 'find', concat_ws(' ', public.person_find_text(c.id), lower(c.notes), lower(h.t), lower(g.t), lower(k.j->>'place'), case when k.j <> '{}'::jsonb then 'name not known' end)) || k.j   -- 101: k
      order by lower(coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, '')), c.id), '[]'::jsonb)
    from public.crm_contacts c
    cross join lateral (select public.met_known(c.id) as j) k   -- 101: with no name, where they were met or a number, to show and to find them by
    cross join lateral (select coalesce(jsonb_agg(jsonb_build_object('property_id', p.id, 'address', p.address, 'role', x.role, 'is_current', x.is_current, 'profile_only', p.profile_only) order by x.is_current desc, x.created_at), '[]'::jsonb) j, string_agg(p.address, ' ') t
        from public.crm_property_links x join public.properties p on p.id = x.property_id
       where x.contact_id = c.id and x.role in ('owner', 'vendor', 'purchaser', 'landlord', 'tenant', 'occupier', 'trustee', 'executor') and btrim(p.address) <> '' and not public.property_is_removed(p.id)
         and not (x.role = 'occupier' and exists (select 1 from public.crm_property_links w where w.contact_id = c.id and w.property_id = x.property_id and w.role = 'owner' and w.is_current))) h   -- 101: a home they own now is said once
    cross join lateral (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'status', l.status, 'place', l.place, 'address', p.address, 'property_id', l.property_id, 'profile_only', p.profile_only,
          'became_file_at', l.became_file_at, 'contact_id', l.contact_id, 'people', public.lead_people_json(l.id), 'card_doc_id', public.lead_card_doc(l.id))
          order by (l.status = 'open' and l.became_file_at is null) desc, l.created_at), '[]'::jsonb) j, string_agg(concat_ws(' ', l.place, p.address, l.came_from), ' ') t
        from public.leads l left join public.properties p on p.id = l.property_id
       where l.contact_id = c.id or l.id in (select lp.lead_id from public.lead_people lp where lp.contact_id = c.id)) g
   where c.archived_at is null
     and not (not exists (select 1 from public.crm_communication_links y join public.crm_communications m on m.id = y.communication_id where y.contact_id = c.id and m.met is not null)   -- 101: someone he met stays when the file at that address is removed, a Might sell too
              and exists (select 1 from public.person_links x where x.contact_id = c.id)
              and not exists (select 1 from public.person_links x where x.contact_id = c.id and (x.property_id is null or not public.property_is_removed(x.property_id)))));
end $$;

CREATE OR REPLACE FUNCTION public.agent_person_archive(p_contact uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare c public.crm_contacts; src text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into c from public.crm_contacts where id = p_contact for update;
  if c.id is null then raise exception 'Person not found'; end if;
  if c.archived_at is not null then raise exception 'Already archived'; end if;
  select x.source into src from public.person_links x where x.contact_id = c.id and x.source not in ('lead', 'lead_person', 'met') order by x.created_at limit 1;   -- 101: 'met'
  if src is not null then raise exception '%', case src when 'property_people' then 'They are on a property file, so they stay' when 'agreement_people' then 'They are on an agreement, so they stay'
    when 'offer_signer' then 'They are on an offer, so they stay' when 'prelisting' then 'They are on a Questions before we meet, so they stay' when 'lawyer_link' then 'They are a lawyer on a file, so they stay'
    else 'They are on The Quiet List, so they stay' end; end if;
  if exists (select 1 from public.property_people x where x.contact_id = c.id) then raise exception 'They are on a property file, so they stay'; end if;
  -- 099: an interest in a home (enquired, open home, private viewing) is not being on its file
  if exists (select 1 from public.crm_property_links x join public.properties pr on pr.id = x.property_id where x.contact_id = c.id and x.is_current and not pr.profile_only and x.role not in ('enquirer', 'open_home_attendee', 'viewing')   -- 101: the lines below
         and not public.property_is_removed(pr.id)
    and not (x.role = 'occupier' and x.source = 'met')) then   -- 101: living at an address is not being on its file
    raise exception 'They are on a property file, so they stay'; end if;
  if exists (select 1 from public.aml_files x where x.contact_id = c.id) then raise exception 'They have an AML file, so they stay'; end if;
  if exists (select 1 from public.leads l where l.status = 'open' and l.became_file_at is null and (l.contact_id = c.id or l.id in (select lp.lead_id from public.lead_people lp where lp.contact_id = c.id))) then
    raise exception 'They have an open goal. Close it first'; end if;
  if exists (select 1 from public.leads l where l.status = 'open' and l.told_by_contact_id = c.id) then raise exception 'They told you about an open lead, so they stay'; end if;
  update public.crm_contacts set archived_at = now(), status = 'archived', archived_by = left(coalesce(auth.jwt()->>'email', 'agent'), 254) where id = c.id;
  return (select jsonb_build_object('id', x.id, 'archived_at', x.archived_at) from public.crm_contacts x where x.id = c.id);
end $$;

-- ── 4. One meeting ───────────────────────────────────────────────────────────────────────────────────────────────────────────
-- "Happy to get updates": a yes, dated the day of the meeting. Never over an earlier no (met_no): theirs; that of anyone they may be (every
-- live record with their name, not only the one asked about); or that of any record, archived too, with the same number, email or handle.
-- Returns yes, already or kept_out. Nothing is sent.
create function public.met_consent(p_contact uuid, p_other uuid, p_how text, p_on date) returns text
language plpgsql security definer set search_path = public as $$
declare cur text; nm text;
begin
  if public.met_no(p_contact) then return 'kept_out'; end if;
  select marketing_consent, public.norm_name(coalesce(nullif(display_name, ''), legal_name, preferred_name, '')) into cur, nm from public.crm_contacts where id = p_contact;
  if cur = 'opted_in' then return 'already'; end if;
  if exists (select 1 from public.crm_contacts c where c.id <> p_contact and public.met_no(c.id) and (c.id = p_other
       or (c.archived_at is null and nm <> '' and nm in (public.norm_name(c.display_name), public.norm_name(c.legal_name), public.norm_name(c.preferred_name)))
       or exists (select 1 from public.crm_contact_methods a join public.crm_contact_methods b on b.contact_id = c.id and b.value_norm = a.value_norm and (b.kind = a.kind or (a.kind in ('mobile', 'phone') and b.kind in ('mobile', 'phone')))
                   where a.contact_id = p_contact and a.kind in ('mobile', 'phone', 'email', 'social') and a.value_norm <> ''))) then return 'kept_out'; end if;
  perform public.agent_contact_save(p_contact, jsonb_build_object('consent', jsonb_build_object('state', 'opted_in',
    'how', case when lower(p_how) in ('door knock', 'open home', 'event') then 'Said yes in person' else left('Said yes: ' || p_how, 200) end, 'on', p_on::text)));
  return 'yes';
end $$;

-- agent_met_save's own rule for a name already at that address (person_find and quick capture are as they were): when a number was typed too,
-- the record that has it (holder), else the one that hasn't (other), which is asked about and never joined silently. Same names and same
-- lock as person_find's own match by name on a property.
create function public.met_name_here(p_name text, p_property uuid, p_phone text, out holder uuid, out other uuid)
language plpgsql security definer set search_path = public as $$
declare nm text := public.norm_name(p_name); ph text := public.crm_norm_value('phone', p_phone); c record;
begin
  if nm = '' or p_property is null or ph = '' or public.person_joint(p_name) then return; end if;
  perform pg_advisory_xact_lock(hashtext('lw0-person:' || p_property::text || ':' || nm));
  select ct.id, exists (select 1 from public.crm_contact_methods m where m.contact_id = ct.id and m.kind in ('mobile', 'phone') and m.value_norm = ph) as has into c
    from public.crm_contacts ct where ct.archived_at is null and nm in (public.norm_name(ct.legal_name), public.norm_name(ct.display_name))
     and exists (select 1 from public.person_links l where l.contact_id = ct.id and l.property_id = p_property) order by 2 desc, ct.created_at, ct.id limit 1;
  if c.has then holder := c.id; else other := c.id; end if;
end $$;

-- a meeting's answer, the same shape from a fresh save and from a repeat
create function public.met_answer(p_touch uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', m.id, 'contact_id', x.contact_id, 'lead_id', x.lead_id, 'property_id', x.property_id, 'address', nullif(p.address, ''),
      'file', p.id is not null and not coalesce(p.profile_only, false), 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'met', m.met,
      'doubt', d.doubt, 'doubt_contact', d.doubt_contact_id) || coalesce(m.met_said, '{}'::jsonb)
    from public.crm_communications m
    left join lateral (select y.* from public.crm_communication_links y where y.communication_id = m.id order by (y.contact_id is not null) desc, y.created_at limit 1) x on true
    left join public.crm_contacts c on c.id = x.contact_id left join public.properties p on p.id = x.property_id
    left join lateral (select z.doubt, z.doubt_contact_id from public.person_links z where z.doubt is not null and not exists (select 1 from public.crm_contacts o where o.id = z.doubt_contact_id and o.archived_at is not null) and ((z.source = 'met' and z.source_id = m.id) or (z.source = 'lead' and z.source_id = x.lead_id)) limit 1) d on true
   where m.id = p_touch;
$$;

create function public.agent_met_save(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare ck text := nullif(btrim(coalesce(p->>'client_key', '')), ''); tid uuid; ts timestamptz := clock_timestamp(); d date;
  how text; who text; nm text; ph text; nt text; ad text; pl text; rk text; rn text; sit text[] := '{}'; t text; v text; hk text; ch text; dir text;
  might boolean; owns boolean; pid uuid; lid uuid; cid uuid; mb text; dbt text; dc uuid; r jsonb; isnew boolean := false; c public.crm_contacts; ex public.crm_property_links; lk uuid; ob jsonb;
  hn text; cons text; pot boolean := false; kf boolean := false; clash text; oth uuid; said jsonb; shut boolean := false; fshut boolean := false;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  if ck is not null and ck !~ '^[A-Za-z0-9_-]{8,64}$' then raise exception 'That capture key is not right'; end if;
  -- the same meeting sent again (the phone never heard the first answer) is that meeting: nothing is made or changed
  if ck is not null then
    perform pg_advisory_xact_lock(hashtext('met-key:' || ck));
    select id into tid from public.crm_communications where client_key = ck;
    if tid is not null then return public.met_answer(tid) || jsonb_build_object('already_saved', true); end if;
  end if;
  begin   -- everything below is undone if the key turns out to be taken (the unique index is the backstop)
  -- ── what was tapped and typed ──
  how := public.lead_text(p, 'how', 80); who := public.lead_text(p, 'who', 80);
  if how = '' then raise exception 'Tap how you met'; end if;
  if who = '' then raise exception 'Tap who they are'; end if;
  if jsonb_typeof(p->'sit') = 'array' then
    for t in select btrim(regexp_replace(regexp_replace(q.x, '[[:cntrl:]]', ' ', 'g'), '\s+', ' ', 'g')) from jsonb_array_elements_text(p->'sit') with ordinality q(x, o) order by q.o loop
      if t = '' or exists (select 1 from unnest(sit) z where lower(z) = lower(t)) then continue; end if;
      if length(t) > 80 then raise exception 'That is too long (80 characters at most)'; end if;
      sit := sit || t;
    end loop;
  end if;
  if coalesce(array_length(sit, 1), 0) > 30 then raise exception 'Too many chips'; end if;
  nm := regexp_replace(public.lead_text(p, 'name', 200), '\s+', ' ', 'g'); ph := public.lead_text(p, 'phone', 40); nt := public.lead_text(p, 'note', 2000);
  ad := public.lead_addr(public.lead_text(p, 'address', 300)); pl := public.lead_text(p, 'place', 300);
  if ad <> '' and ad !~ '\d' then pl := coalesce(nullif(pl, ''), ad); ad := ''; end if;   -- a suburb only is a place, never a property
  if nullif(p->>'property_id', '') is not null then
    begin pid := (p->>'property_id')::uuid; exception when others then raise exception 'Property not found'; end;
    if not exists (select 1 from public.properties where id = pid) then raise exception 'Property not found'; end if;
  end if;
  if nm = '' and ph = '' and ad = '' and pl = '' and nt = '' and pid is null then raise exception 'Add a name, a number, where they live or a word more'; end if;
  if ph <> '' and public.crm_norm_value('phone', ph) !~ '\d{5}' then raise exception 'Check the phone number'; end if;
  rk := public.lead_text(case when jsonb_typeof(p->'run') = 'object' then p->'run' else '{}'::jsonb end, 'kind', 20); rn := public.lead_text(case when jsonb_typeof(p->'run') = 'object' then p->'run' else '{}'::jsonb end, 'name', 120);
  if rk not in ('', 'door', 'event') then raise exception 'That run is not right'; end if;
  if coalesce(p->>'at', '') <> '' then
    begin ts := (p->>'at')::timestamptz; exception when others then raise exception 'Check the date'; end;
    if ts > now() + interval '1 day' then raise exception 'That date is in the future'; end if;
  end if;
  d := (ts at time zone 'Pacific/Auckland')::date;
  begin owns := coalesce((p->>'owns')::boolean, false); exception when others then owns := false; end;
  might := lower(who) = 'might sell';
  hk := case lower(how) when 'door knock' then 'door_knocking' when 'open home' then 'open_home' when 'event' then 'event' when 'phone call' then 'phone' when 'portal enquiry' then 'online'
    when 'someone told me' then 'referral' when 'spotted online' then 'online' else 'other' end;
  ch := case lower(how) when 'door knock' then 'door_knock' when 'open home' then 'open_home' when 'event' then 'event' when 'phone call' then 'call' else 'other' end;
  -- "Someone told me" and "Spotted online" are not a talk with them; an enquiry came from them
  dir := case lower(how) when 'someone told me' then 'internal' when 'spotted online' then 'internal' when 'portal enquiry' then 'in' else 'out' end;
  -- the words the source doesn't say: the chip's own when the source loses them, and the run's name
  hn := left(concat_ws(', ', case when lower(how) in ('portal enquiry', 'someone told me') or hk = 'other' then how end, nullif(rn, '')), 200);

  if might then
    -- ── might sell: a lead, by quick capture's own function, so its address matching and its refusals are the same ──
    -- a name already at that address with a number that isn't theirs: on the lead as someone new, with the question on the lead
    if nm <> '' and ph <> '' then
      if pid is null and length(ad) >= 3 then
        perform pg_advisory_xact_lock(hashtext('lw1-address:' || lower(ad)));   -- the address, then the name: the order everyone else's save takes them
        select o.id into pid from public.properties o where lower(public.lead_addr(o.address)) = lower(ad) order by o.created_at limit 1;
      end if;
      select x.holder, x.other into cid, oth from public.met_name_here(nm, pid, ph) x;
      if cid is not null then kf := exists (select 1 from public.crm_contact_methods x where x.contact_id = cid and x.got = 'found' and x.kind in ('mobile', 'phone') and x.value_norm = public.crm_norm_value('phone', ph)); end if;
    end if;
    r := public.agent_lead_create(jsonb_strip_nulls(jsonb_build_object('kind', 'seller', 'place', pl, 'address', ad, 'property_id', p->>'property_id', 'different', p->'different',
      'came_from', left(concat_ws(', ', how, nullif(rn, '')), 200), 'source', hk, 'notes', nt, 'contact_id', cid, 'name', case when oth is null then nm end, 'phone', case when oth is null then ph end, 'phone_got', 'given', 'client_key', ck)));
    lid := (r->>'id')::uuid; pid := (r->>'property_id')::uuid; kf := kf or coalesce((r->'person'->>'kept_found')::boolean, false);
    if r->'person'->>'contact_id' is null then
      -- no name and no number: the person is made anyway, so the chips have somewhere to live
      insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', case when oth is null then '' else nm end, 'lead', 'unknown', 'lead') returning id into cid;
      perform public.agent_lead_person(lid, jsonb_build_object('as', 'main', 'contact_id', cid)); isnew := true;
      if oth is not null then
        perform public.lead_method(cid, 'phone', ph, null, 'given', null, null);
        select x.contact_id, x.words into dc, dbt from public.lead_possible_same(cid) x;
        if dbt is null or dbt not like 'Same name and the same %' then dc := oth; dbt := null; end if;
        dbt := coalesce(dbt, 'Same name at the same address as ' || (select coalesce(nullif(display_name, ''), legal_name, preferred_name, '') from public.crm_contacts where id = oth) || ', already on record, but this number is not one of theirs. Check whether they are the same person.');
        update public.person_links set matched_by = 'new', doubt = dbt, doubt_contact_id = dc, updated_at = now() where source = 'lead' and source_id = lid;
      end if;
    else
      cid := (r->'person'->>'contact_id')::uuid; isnew := r->'person'->>'matched_by' = 'new'; dbt := r->'person'->>'doubt'; dc := (r->'person'->>'doubt_contact')::uuid;
    end if;
    perform public.contact_take(cid, false);
  else
    -- ── everyone else: a person, never a lead ──
    if pid is null and length(ad) >= 3 then
      -- the same matching and the same words as quick capture, so a meeting kept on the phone asks "Same place?" the same way
      if not coalesce((p->>'different')::boolean, false) and not exists (select 1 from public.properties o where lower(public.lead_addr(o.address)) = lower(ad)) then
        select o.address into clash from public.properties o where o.address <> '' and public.appraisal_addr_same(o.address, ad) order by o.created_at limit 1;
        if clash is not null then raise exception 'That address looks like one on record as "%". Choose it, or say it is a different property', clash; end if;
      end if;
      select x.property_id into pid from public.lead_property_for(ad) x;
    end if;
    if pid is not null and public.property_is_removed(pid) then raise exception 'That address is a property file in Removed. Bring it back first'; end if;
    if nm <> '' then
      for i in 1 .. 2 loop
        select x.holder, x.other into cid, oth from public.met_name_here(nm, pid, ph) x; mb := 'name'; dbt := null; dc := null;
        if cid is null and oth is not null then   -- the number typed is not one of theirs: someone new, and a question below
          insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', nm, 'met', 'unknown') returning id into cid; mb := 'new';
        elsif cid is null then
          select x.contact_id, x.matched_by, x.doubt, x.doubt_contact into cid, mb, dbt, dc from public.person_find(nm, null, null, pid, true, 'met') x;
        end if;
        isnew := mb = 'new';
        perform public.contact_take(cid, false);
        exit when exists (select 1 from public.crm_contacts where id = cid and archived_at is null);
        if i = 2 then raise exception 'Busy, try again'; end if;   -- joined to someone else at this very moment, twice
      end loop;
    else
      insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', '', 'met', 'unknown') returning id into cid; isnew := true;
    end if;
    if ph <> '' then
      kf := exists (select 1 from public.crm_contact_methods x where x.contact_id = cid and x.got = 'found' and x.kind in ('mobile', 'phone') and x.value_norm = public.crm_norm_value('phone', ph));
      perform public.lead_method(cid, 'phone', ph, null, 'given', null, null);
    end if;
    if isnew and dbt is null then select x.contact_id, x.words into dc, dbt from public.lead_possible_same(cid) x; end if;
    if oth is not null and isnew and (dbt is null or dbt not like 'Same name and the same %') then
      dc := oth; dbt := 'Same name at the same address as ' || (select coalesce(nullif(display_name, ''), legal_name, preferred_name, '') from public.crm_contacts where id = oth) || ', already on record, but this number is not one of theirs. Check whether they are the same person.';
    end if;
  end if;

  -- ── the meeting: one touch, with the chips exactly as tapped ──
  insert into public.crm_communications (channel, direction, occurred_at, summary, source, client_key, met)
  values (ch, dir, ts, nullif(concat_ws(' · ', case when ch = 'other' then how end, nullif(rn, ''), nullif(nt, '')), ''), 'met', ck,
    jsonb_strip_nulls(jsonb_build_object('how', how, 'who', who, 'sit', to_jsonb(sit), 'run', nullif(rn, ''), 'run_kind', nullif(rk, ''), 'street', nullif(public.lead_text(p, 'street', 200), ''),
      'place', nullif(coalesce(nullif(pl, ''), case when pid is null then ad end), ''), 'owns', case when not might and (pid is not null or pl <> '') then owns end)))
  returning id into tid;
  insert into public.crm_communication_links (communication_id, contact_id, property_id, role, matched_by, lead_id) values (tid, cid, pid, 'about', 'manual', lid);
  if dir <> 'internal' then update public.crm_contacts set last_contacted_at = greatest(coalesce(last_contacted_at, ts), ts) where id = cid; end if;
  if not might then
    insert into public.person_links (contact_id, source, source_id, property_id, role, matched_by, doubt, doubt_contact_id) values (cid, 'met', tid, pid, null, case when isnew then 'new' else coalesce(mb, 'name') end, dbt, dc);
  end if;

  -- ── where they live: they own it (a potential seller, not a lead), or they only live there. Never a timeline, a lead or a file ──
  -- a home they said they own, known only by its suburb, makes them a potential seller all the same (Tim, 17 December: "if they own a
  -- property, one day they will sell"), with no property made
  -- (review 2) unless a property file says they no longer own it, or (review 3) their link was ended since this meeting took place (one kept on
  -- the phone arrives late), or it can't be told which came first: that stays, and the answer says so
  fshut := owns and not might and pid is not null and public.met_file_ended(cid, pid);
  shut := fshut or (owns and not might and pid is not null and exists (select 1 from public.crm_property_links z where z.contact_id = cid and z.property_id = pid and z.role = 'owner' and not z.is_current and not coalesce(ts > public.met_ended_at(z.id), false)));
  pot := owns and not might and (pid is not null or pl <> '') and not shut;
  if pid is not null and not might then
    select * into ex from public.crm_property_links z where z.contact_id = cid and z.property_id = pid and z.role = 'owner';
    if owns then
      if (ex.id is null or not ex.is_current) and not shut then
        ob := case when ex.id is null then '{}'::jsonb else public.contact_own_state(ex.id) end;
        -- one he ended himself, or a lead's from when the lead was theirs, is opened again as his when this meeting came after; one a property file ended stays ended
        insert into public.crm_property_links as y (contact_id, property_id, role, is_current, notes, source)
        values (cid, pid, 'owner', true, 'Told you when you met, ' || to_char(d, 'FMDD Mon YYYY'), 'relab_tim')
        on conflict (contact_id, property_id, role) do update set is_current = true, ended_on = null, notes = coalesce(y.notes, excluded.notes), source = case when y.source = 'lead' then excluded.source else y.source end
        returning id into lk;
        if public.contact_own_state(lk) is distinct from ob then
          perform public.contact_change_put(cid, 'owns_add', lk, case when ex.id is null then 'Owns: ' else 'What they own changed: ' end || public.contact_lbl((select address from public.properties where id = pid)), ob, public.contact_own_state(lk),
            jsonb_build_array(jsonb_build_object('table', 'crm_communications', 'id', tid)));   -- which meeting it came from: that meeting's own time is when they said so
        end if;
      end if;
    elsif ex.id is null or not ex.is_current then
      insert into public.crm_property_links as y (contact_id, property_id, role, is_current, source) values (cid, pid, 'occupier', true, 'met')
      on conflict (contact_id, property_id, role) do update set is_current = case when y.source = 'met' then true else y.is_current end, ended_on = case when y.source = 'met' then null else y.ended_on end;
    end if;
  end if;
  perform public.met_lives_end(cid);   -- met living there before, and now they own it (or might sell it)

  -- ── how they met: only when they have none (a person made just now may have been given the bare source by the lead's own save) ──
  select * into c from public.crm_contacts where id = cid;
  if c.how_met is null or (isnew and c.met_on is null and c.how_met_note is null) then
    perform public.agent_contact_save(cid, jsonb_build_object('how_met', jsonb_build_object('how', hk, 'on', d::text, 'note', hn)));
  end if;

  -- ── the chips, as tags (Pipeline views' own function), and their yes to updates ──
  perform public.agent_person_tag(cid, btrim(left(who, 40)), true);
  foreach t in array sit loop perform public.agent_person_tag(cid, btrim(left(t, 40)), true); end loop;
  if pot then perform public.agent_person_tag(cid, 'Potential seller', true); end if;
  if exists (select 1 from unnest(sit) z where lower(z) = 'happy to get updates') then cons := public.met_consent(cid, dc, how, d); end if;

  -- what the save has to tell him, kept with the touch so the same meeting sent again says the same. onto: the record he already had
  said := jsonb_build_object('consent', cons, 'potential_seller', pot, 'kept_found', kf, 'new_person', isnew, 'file_ended', case when fshut then (select jsonb_build_array(q.address) from public.properties q where q.id = pid) else '[]'::jsonb end,
    'ended_since', case when shut and not fshut then (select jsonb_build_array(q.address) from public.properties q where q.id = pid) else '[]'::jsonb end, 'onto', case when not isnew then (select coalesce(nullif(btrim(x.legal_name), ''), nullif(btrim(x.display_name), ''), x.preferred_name, '') from public.crm_contacts x where x.id = cid) end);
  update public.crm_communications set met_said = said where id = tid;
  return public.met_answer(tid) || jsonb_build_object('already_saved', false);
  exception when unique_violation then
    if ck is not null then select id into tid from public.crm_communications where client_key = ck; end if;
    if ck is null or tid is null then raise; end if;
    return public.met_answer(tid) || jsonb_build_object('already_saved', true);
  end;
end $$;

-- ── 5. To tidy, at his desk ──────────────────────────────────────────────────────────────────────────────────────────────────
-- people met in the last 30 days still with a gap: no name, or nothing on where things stand (no such chip at the meeting and no other
-- tag since), until he taps Done
create function public.agent_met_tidy() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(q) - 'rn' order by q.at desc), '[]'::jsonb) from (
    select m.id, x.contact_id, coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, '') as name, m.occurred_at as at, m.channel, m.met->>'how' as how, m.met->>'who' as who,
        m.met->>'run' as run, coalesce(nullif(p.address, ''), m.met->>'place', '') as place, x.lead_id, g.tags,
        coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, '') = '' as needs_name, s.needs_sit,
        row_number() over (partition by x.contact_id order by m.occurred_at desc, m.id) as rn
      from public.crm_communications m
      join lateral (select y.* from public.crm_communication_links y where y.communication_id = m.id and y.contact_id is not null order by y.created_at limit 1) x on true
      join public.crm_contacts c on c.id = x.contact_id and c.archived_at is null
      left join public.properties p on p.id = x.property_id
      cross join lateral (select coalesce(jsonb_agg(k.name order by k.name), '[]'::jsonb) as tags from public.crm_contact_tags ct join public.crm_tags k on k.id = ct.tag_id where ct.contact_id = c.id) g
      cross join lateral (select coalesce(jsonb_array_length(m.met->'sit'), 0) = 0 and not exists (select 1 from jsonb_array_elements_text(g.tags) z
          where lower(z) not in ('potential seller', 'might sell', 'buyer', 'neighbour', 'just met', lower(btrim(left(m.met->>'who', 40))))) as needs_sit) s
     where m.met is not null and m.met_tidied_at is null and m.occurred_at > now() - interval '30 days') q
   where q.rn = 1 and (q.needs_name or q.needs_sit));
end $$;

-- Done is about the person: every meeting of theirs leaves the list. Off puts back the ones that Done took off
create function public.agent_met_tidied(p_touch uuid, p_on boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m public.crm_communications;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into m from public.crm_communications where id = p_touch and met is not null;
  if m.id is null then raise exception 'Not found'; end if;
  update public.crm_communications c set met_tidied_at = case when coalesce(p_on, true) then now() end
   where c.met is not null and (c.id = m.id or exists (select 1 from public.crm_communication_links x join public.crm_communication_links y on y.contact_id = x.contact_id where x.communication_id = m.id and y.communication_id = c.id))
     and case when coalesce(p_on, true) then c.met_tidied_at is null else c.id = m.id or c.met_tidied_at = m.met_tidied_at end;
  select * into m from public.crm_communications where id = p_touch;
  return jsonb_build_object('id', m.id, 'tidied_at', m.met_tidied_at);
end $$;

-- what he adds at his desk: a name, and where things stand (tags, and their yes to updates by the same rule as at the door). The touch
-- keeps what was tapped at the meeting.
create function public.agent_met_add(p_touch uuid, p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m public.crm_communications; cid uuid; nm text; t text; cons text; l public.person_links; dc uuid; dbt text; n int := 0;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  select * into m from public.crm_communications where id = p_touch and met is not null;
  if m.id is null then raise exception 'Not found'; end if;
  select x.contact_id into cid from public.crm_communication_links x where x.communication_id = m.id and x.contact_id is not null order by x.created_at limit 1;
  if cid is null then raise exception 'Person not found'; end if;
  perform public.contact_take(cid, false);
  if not exists (select 1 from public.crm_contacts where id = cid and archived_at is null) then raise exception 'Person not found'; end if;
  nm := regexp_replace(public.lead_text(p, 'name', 200), '\s+', ' ', 'g');
  if nm <> '' then perform public.agent_contact_save(cid, jsonb_build_object('name', nm)); end if;
  if jsonb_typeof(p->'sit') = 'array' then
    if jsonb_array_length(p->'sit') > 30 then raise exception 'Too many chips'; end if;
    for t in select distinct btrim(regexp_replace(regexp_replace(q.x, '[[:cntrl:]]', ' ', 'g'), '\s+', ' ', 'g')) from jsonb_array_elements_text(p->'sit') q(x) loop
      if t = '' then continue; end if;
      perform public.agent_person_tag(cid, btrim(left(t, 40)), true); n := n + 1;
      if lower(t) = 'happy to get updates' then cons := 'ask'; end if;
    end loop;
  end if;
  if nm = '' and n = 0 then raise exception 'Nothing to save'; end if;
  -- a name added now may be someone he already had: asked, never joined
  select * into l from public.person_links where source = 'met' and source_id = m.id and contact_id = cid;
  if nm <> '' and l.id is not null and l.matched_by = 'new' and l.doubt is null and l.resolved_at is null then
    select x.contact_id, x.words into dc, dbt from public.lead_possible_same(cid) x;
    if dbt is not null then update public.person_links set doubt = dbt, doubt_contact_id = dc, updated_at = now() where id = l.id; end if;
  end if;
  -- a yes tapped at the desk is one he remembers from the meeting, so it carries the meeting's day
  if cons = 'ask' then cons := public.met_consent(cid, coalesce(dc, l.doubt_contact_id), m.met->>'how', (m.occurred_at at time zone 'Pacific/Auckland')::date); end if;
  return public.met_answer(m.id) || jsonb_build_object('consent', cons);
end $$;

-- "Same person?" from a meeting: all of them (Home), or one person's (their page), either side of the question. Not while either is
-- archived; the question itself is kept, so it is asked again if they are brought back
create function public.agent_met_doubts(p_contact uuid default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('link_id', x.id, 'contact_id', x.contact_id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'doubt', x.doubt,
      'other_id', o.id, 'other_name', coalesce(nullif(o.display_name, ''), o.legal_name, o.preferred_name, ''), 'touch', m.id, 'at', m.occurred_at, 'how', m.met->>'how',
      'place', coalesce(nullif(p.address, ''), m.met->>'place', '')) order by m.occurred_at desc), '[]'::jsonb)
    from public.person_links x join public.crm_communications m on m.id = x.source_id join public.crm_contacts c on c.id = x.contact_id and c.archived_at is null
    left join public.crm_contacts o on o.id = x.doubt_contact_id left join public.properties p on p.id = x.property_id
   where x.source = 'met' and x.doubt is not null and o.archived_at is null and (p_contact is null or p_contact in (x.contact_id, x.doubt_contact_id)));
end $$;

-- what a person's page adds: where they live (never as owning it), a suburb they gave, and any "Same person?"
create function public.agent_met_about(p_contact uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return jsonb_build_object('doubts', public.agent_met_doubts(p_contact),
    'lives', (select coalesce(jsonb_agg(jsonb_build_object('property_id', p.id, 'address', p.address, 'file', not p.profile_only) order by x.created_at desc), '[]'::jsonb)
      from public.crm_property_links x join public.properties p on p.id = x.property_id where x.contact_id = p_contact and x.role = 'occupier' and x.source = 'met' and x.is_current and not public.property_is_removed(p.id)
       and not exists (select 1 from public.crm_property_links w where w.contact_id = x.contact_id and w.property_id = x.property_id and w.role = 'owner' and w.is_current)),   -- marked the owner on their page since
    'met', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'at', m.occurred_at, 'how', m.met->>'how', 'run', m.met->>'run', 'place', m.met->>'place', 'sit', m.met->'sit') order by m.occurred_at desc), '[]'::jsonb)
      from public.crm_communications m where m.met is not null and exists (select 1 from public.crm_communication_links x where x.communication_id = m.id and x.contact_id = p_contact)));
end $$;

-- ── 6. Who may call what ─────────────────────────────────────────────────────────────────────────────────────────────────────
revoke all on function public.agent_tap_hide(text, text, boolean), public.agent_tap_rename(text, text, text), public.agent_met_save(jsonb), public.agent_met_add(uuid, jsonb), public.agent_met_tidy(),
  public.agent_met_tidied(uuid, boolean), public.agent_met_doubts(uuid), public.agent_met_about(uuid) from public, anon;
grant execute on function public.agent_tap_hide(text, text, boolean), public.agent_tap_rename(text, text, text), public.agent_met_save(jsonb), public.agent_met_add(uuid, jsonb), public.agent_met_tidy(),
  public.agent_met_tidied(uuid, boolean), public.agent_met_doubts(uuid), public.agent_met_about(uuid) to authenticated;
revoke all on function public.met_no(uuid), public.met_known(uuid), public.met_name_here(text, uuid, text), public.met_carry(uuid, uuid), public.met_person_join(uuid, uuid, uuid), public.met_file_ended(uuid, uuid), public.met_owned_at(uuid, uuid), public.met_ended_at(uuid), public.met_consent(uuid, uuid, text, date), public.met_answer(uuid), public.met_lives_end(uuid) from public, anon, authenticated;
