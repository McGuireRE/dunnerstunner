-- 085: Contact chips: who you met, in a few taps, and "Edit these chips" (onboarding/CONTACT-CHIPS-PLAN.md). Tim, 17 December 2026,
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
--   Replaced from their LIVE text (md5 of the live body, read 25 December 2026), only the lines marked 085 changed or added; same
--   signature, security, search_path and grants:
--     agent_tap_extra              ef016201de2ecf974e3e1b3e3795e410   adding a chip shows it again if it was hidden
--     agent_person_link_resolve    2e06cd85272d11d6391d5f917f541a03   a question about someone saved from a meeting is met_person_join's; others as today
--     lead_person_join             4e7abe2bf7289e581e7ca83c1ce9ad3e   also runs for a meeting with no lead
--     agent_people                 fb01deb5cd01d8d5a59876ede8a9a8ec   people saved from a meeting are on People, and one with no name says what is known
--     agent_person_archive         c7cef193fa13420bbb3bdc8367c47fe6   a meeting never stops him archiving someone
--     lead_doubts_json             429da250d8880c782112e8830530c773   (read 24 December 2026) a lead from a meeting doesn't ask about someone archived
--   New, Tim's (security definer, is_agent first, closed to PUBLIC and anon): agent_tap_hide, agent_tap_rename, agent_met_save,
--     agent_met_add, agent_met_tidy, agent_met_tidied, agent_met_doubts, agent_met_about.
--   New, internal (nobody may call them): met_no, met_name_here, met_join_take, met_person_join, met_carry, met_consent, met_answer,
--     met_lives_end, met_file_ended, met_owned_at, met_ended_at, met_carry_no.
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
-- ended, and the answer says so. A no to emails comes across when only the record he already had was met too (met_carry_no). A link a
-- property file holds is opened with nothing to undo. "Potential seller" stays when either record owns another home now.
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
  for r in select * from (values ('agent_tap_extra', 'ef016201de2ecf974e3e1b3e3795e410'), ('agent_person_link_resolve', '2e06cd85272d11d6391d5f917f541a03'),
      ('lead_person_join', '4e7abe2bf7289e581e7ca83c1ce9ad3e'), ('agent_people', 'fb01deb5cd01d8d5a59876ede8a9a8ec'), ('agent_person_archive', 'c7cef193fa13420bbb3bdc8367c47fe6'),
      ('lead_doubts_json', '429da250d8880c782112e8830530c773')) v(fn, was) loop
    if (select md5(p.prosrc) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = r.fn) is distinct from r.was then
      raise exception 'STOPPED: % is not the function 085 was written from. Read it again and put 085''s marked lines into it', r.fn;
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
    on conflict (list, lower(trim(item))) do update set archived_at = null, hidden = false returning * into r;   -- 085: and shown again if it was hidden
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
  check (source in ('property_people', 'agreement_people', 'prelisting', 'offer_signer', 'lawyer_link', 'ql_listing', 'ql_seller_lead', 'lead', 'lead_person', 'met'));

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
  perform public.met_carry_no(d.id, t.id);
  select * into t from public.crm_contacts where id = p_target;
  if d.marketing_consent = 'opted_in' and t.marketing_consent = 'unknown' and not public.met_no(t.id) then
    perform public.agent_contact_save(t.id, jsonb_build_object('consent', jsonb_build_object('state', 'opted_in', 'how', coalesce(d.consent_source, ''),
      'on', coalesce((d.consent_at at time zone 'Pacific/Auckland')::date::text, ''))));
  end if;
  if d.last_contacted_at is not null then update public.crm_contacts set last_contacted_at = greatest(coalesce(last_contacted_at, d.last_contacted_at), d.last_contacted_at) where id = t.id; end if;
end $$;

-- the no alone (review 3): also run when only the kept record was met, where nothing else of the join changes. True when it turned their yes
-- to emails into a no. An archived record keeps the no as well (a lead's question can still be joined to one, as today)
create function public.met_carry_no(p_dup uuid, p_target uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare d public.crm_contacts; t public.crm_contacts; em public.crm_contact_methods; how text; d_on text; w jsonb;
begin
  select * into d from public.crm_contacts where id = p_dup; select * into t from public.crm_contacts where id = p_target;
  if d.id is null or t.id is null or d.id = t.id then return false; end if;
  -- the ways to reach them have come across already (the resolve copies those the kept record hasn't); one it had keeps the newer record's opt out
  update public.crm_contact_methods m set opted_out_at = q.at from (select x.kind, x.value_norm, min(x.opted_out_at) as at from public.crm_contact_methods x
      where x.contact_id = d.id and x.opted_out_at is not null and x.value_norm <> '' group by x.kind, x.value_norm) q
   where m.contact_id = t.id and m.opted_out_at is null and m.value_norm = q.value_norm and (m.kind = q.kind or (m.kind in ('mobile', 'phone') and q.kind in ('mobile', 'phone')));
  if d.status = 'do_not_contact' and t.archived_at is null then update public.crm_contacts set status = 'do_not_contact' where id = t.id and status <> 'do_not_contact'; end if;
  if t.marketing_consent = 'opted_out' then return false; end if;
  if d.marketing_consent = 'opted_out' then how := coalesce(d.consent_source, ''); d_on := (d.consent_at at time zone 'Pacific/Auckland')::date::text;
  elsif t.marketing_consent = 'opted_in' or (t.archived_at is not null and d.status = 'do_not_contact') then   -- an archived record can't hold do not contact, so its answer does
    select * into em from public.crm_contact_methods x where x.contact_id = d.id and x.kind = 'email' and x.opted_out_at is not null order by x.opted_out_at limit 1;
    if em.id is null and d.status <> 'do_not_contact' then return false; end if;
    how := left('From the record joined on ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY') || ': ' || case when em.id is not null then 'no to emails at ' || em.value else 'do not contact' end, 200);
    d_on := (em.opted_out_at at time zone 'Pacific/Auckland')::date::text;
  else return false; end if;
  if t.archived_at is null then
    perform public.agent_contact_save(t.id, jsonb_build_object('consent', jsonb_build_object('state', 'opted_out', 'how', how, 'on', coalesce(d_on, ''))));
  else   -- agent_contact_save refuses an archived record: the same columns and the same line in their history
    w := jsonb_build_object('state', t.marketing_consent, 'how', t.consent_source, 'at', t.consent_at);
    update public.crm_contacts set marketing_consent = 'opted_out', consent_source = nullif(how, ''), consent_at = (coalesce(d_on::date, (now() at time zone 'Pacific/Auckland')::date) + time '12:00') at time zone 'Pacific/Auckland' where id = t.id;
    perform public.contact_change_put(t.id, 'consent', null, 'Emails from you: ' || case t.marketing_consent when 'opted_in' then 'Yes' else 'Not asked' end || ' to No' || coalesce(', ' || nullif(how, ''), ''), w,
      (select jsonb_build_object('state', c.marketing_consent, 'how', c.consent_source, 'at', c.consent_at) from public.crm_contacts c where c.id = t.id));
  end if;
  return t.marketing_consent = 'opted_in';
end $$;

CREATE OR REPLACE FUNCTION public.lead_person_join(p_lead uuid, p_dup uuid, p_target uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare d public.lead_people; t public.lead_people; l public.leads; w public.crm_profiles; gone boolean; said text; dt text := to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY');
begin
  if (p_lead is null and coalesce(current_setting('app.met_join', true), '') <> 'on') or p_dup is null or p_target is null or p_dup = p_target then return; end if;   -- 085: no lead only from met_person_join, where only the part from (F1) down does anything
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
  -- what they want: a person-level want moves to the target when the target has none of that kind; otherwise it goes onto this goal if
  -- the goal has none; otherwise every filled field is written into the kept person's notes under a dated line, and the row stays on the
  -- archived record (two records can share a name, so the words never name them: "the record joined on <date>")
  for w in select * from public.crm_profiles where contact_id = p_dup and lead_id is null loop
    if not exists (select 1 from public.crm_profiles x where x.contact_id = p_target and x.lead_id is null and x.profile_type = w.profile_type) then
      update public.crm_profiles set contact_id = p_target where id = w.id;
    elsif p_lead is not null and   -- 085: with no lead there is no goal to put it on
      not exists (select 1 from public.crm_profiles x where x.lead_id = p_lead) and w.profile_type = (case when l.kind = 'seller' then 'seller' else 'buyer' end) then   -- 085: the line above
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
  -- 063: their photos and documents come across too (the records; where each file is kept never changes)
  perform set_config('app.person_join', 'on', true);   -- 063
  update public.property_documents set contact_id = p_target where contact_id = p_dup;   -- 063
  perform set_config('app.person_join', 'off', true);   -- 063
  -- the archived record says who it was joined to (its page links there)
  update public.crm_contacts set custom = coalesce(custom, '{}'::jsonb) || jsonb_build_object('joined_to', p_target) where id = p_dup;
end $function$;

-- "Same person" about someone saved from a meeting: both records, and every row of the newer one the join moves, taken without waiting (as
-- contact_take: 8 tries, about 2.4 s, then "Busy, try again" with nothing changed). Tim's lead screens take the lead first, then the person.
create function public.met_join_take(p_dup uuid, p_target uuid) returns void
language plpgsql security definer set search_path = public as $$
declare w text;
begin
  for i in 1 .. 8 loop
    begin
      perform 1 from public.crm_contacts where id in (p_dup, p_target) order by id for update nowait;   -- nothing new can point at either from here
      perform 1 from public.person_links where contact_id in (p_dup, p_target) or doubt_contact_id = p_dup for update nowait;
      perform 1 from public.leads where contact_id = p_dup or told_by_contact_id = p_dup or id in (select x.lead_id from public.lead_people x where x.contact_id = p_dup) for no key update nowait;
      perform 1 from public.lead_people where lead_id in (select x.lead_id from public.lead_people x where x.contact_id = p_dup) for update nowait;
      perform 1 from public.crm_contact_methods where contact_id in (p_dup, p_target) for update nowait;
      perform 1 from public.crm_communication_links where contact_id = p_dup for no key update nowait;
      perform 1 from public.crm_property_links where contact_id in (p_dup, p_target) for no key update nowait;
      perform 1 from public.crm_tasks where contact_id = p_dup for no key update nowait;
      perform 1 from public.property_people where contact_id = p_dup for no key update nowait;   -- a question from a file: the file's own rows too
      perform 1 from public.agreement_people where contact_id = p_dup and signed_at is null for no key update nowait;
      perform 1 from public.qa_answers where contact_id = p_dup for no key update nowait;
      perform 1 from public.ql_listings where vendor_contact_id = p_dup for no key update nowait;
      exit;
    exception when lock_not_available then
      if i = 8 then raise exception 'Busy, try again'; end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
  select case when id = p_target then 'The record you already had' else 'The newer record' end into w from public.crm_contacts where id in (p_dup, p_target) and archived_at is not null order by (id = p_target) desc limit 1;
  if w is not null then raise exception '% is archived, so the two can''t be joined. Nothing has changed. Bring them back from the foot of People first', w; end if;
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
  select x.source into src from public.person_links x where x.contact_id = p_dup and x.source not in ('met', 'lead', 'lead_person') order by x.created_at limit 1;
  if src is null and exists (select 1 from public.property_people x where x.contact_id = p_dup) then src := 'property_people'; end if;
  if src is null and exists (select 1 from public.aml_files x where x.contact_id = p_dup) then src := 'aml'; end if;
  if src is not null then raise exception 'The newer record %, so the two can''t be joined. Nothing has changed, and the question stays',
    case when p_file is not null and src not in ('lawyer_link', 'aml') then 'is also ' when src <> 'aml' then 'is ' else '' end || case src when 'property_people' then 'on a property file' when 'agreement_people' then 'on an agreement'
      when 'offer_signer' then 'on an offer' when 'prelisting' then 'on a Questions before we meet' when 'lawyer_link' then 'a lawyer on a file' when 'aml' then 'has an AML file' else 'on The Quiet List' end; end if;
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
    perform set_config('app.met_join', 'on', true); perform public.lead_person_join(null, p_dup, p_target); perform set_config('app.met_join', 'off', true);
  end if;
  if (select custom->>'joined_to' from public.crm_contacts where id = p_dup) is distinct from p_target::text then
    raise exception 'Something still names the newer record, so the two can''t be joined. Nothing has changed, and the question stays'; end if;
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
  -- the questions left: one between these two is answered; one that asked about the newer record asks about the kept one now
  update public.person_links set matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = auth.jwt()->>'email', updated_at = now()
   where contact_id = p_target and doubt is not null and doubt_contact_id in (p_dup, p_target);
  update public.person_links set doubt_contact_id = p_target, updated_at = now() where doubt_contact_id = p_dup and doubt is not null and contact_id <> p_target;
  perform public.met_carry(p_dup, p_target);
  return jsonb_build_object('file_ended', to_jsonb(ended), 'ended_since', to_jsonb(since), 'tag_off', tg, 'emails_no', yes and (select c.marketing_consent = 'opted_out' from public.crm_contacts c where c.id = p_target));
end $$;

CREATE OR REPLACE FUNCTION public.agent_person_link_resolve(p_link uuid, p_same boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare l public.person_links; target uuid;
  mt boolean := false; said jsonb; mk boolean := false;   -- 085
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.person_links where id = p_link for update;
  if l.id is null then raise exception 'Not found'; end if;
  if l.doubt is null then raise exception 'Nothing to check here'; end if;
  if p_same then
    target := l.doubt_contact_id;
    if target is null then raise exception 'There is no other person to join this to'; end if;
    mt := l.source = 'met' or exists (select 1 from public.crm_communication_links x join public.crm_communications m on m.id = x.communication_id where x.contact_id = l.contact_id and m.met is not null);   -- 085: about someone saved from a meeting, wherever the question came from: all of them is joined, or nothing is
    if mt then perform public.met_join_take(l.contact_id, target); end if;   -- 085: taken without waiting; an archived record is refused
    update public.person_links set contact_id = target, matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = auth.jwt()->>'email', updated_at = now() where id = l.id;
    insert into public.crm_contact_methods (contact_id, kind, label, value, value_norm, is_primary, opted_out_at, bounced_at, source, got, found_where, found_on)
      select target, m.kind, m.label, m.value, m.value_norm, false, m.opted_out_at, m.bounced_at, m.source, m.got, m.found_where, m.found_on from public.crm_contact_methods m where m.contact_id = l.contact_id
      on conflict (contact_id, kind, value_norm) do nothing;
    if l.source = 'property_people' then update public.property_people set contact_id = target where id = l.source_id and contact_id is not distinct from l.contact_id;
    elsif l.source = 'agreement_people' then update public.agreement_people set contact_id = target where id = l.source_id and signed_at is null and contact_id is not distinct from l.contact_id;
    elsif l.source = 'ql_listing' then update public.ql_listings set vendor_contact_id = target where id = l.source_id and vendor_contact_id is not distinct from l.contact_id;
    elsif l.source = 'prelisting' then update public.qa_answers set contact_id = target where source = 'questionnaire' and source_ref = l.source_id and contact_id is not distinct from l.contact_id;
    elsif l.source = 'ql_seller_lead' then update public.qa_answers set contact_id = target where source = 'quiet_list_seller_form' and source_ref = l.source_id and contact_id is not distinct from l.contact_id;
    elsif l.source in ('lead', 'lead_person') and not mt then perform public.lead_person_join(case when l.source = 'lead' then l.source_id else (select x.lead_id from public.lead_people x where x.id = l.source_id) end, l.contact_id, target);   -- 061, 085: not mt
    end if;
    if mt then said := public.met_person_join(l.contact_id, target, case when l.source not in ('met', 'lead', 'lead_person') then l.id end); end if;   -- 085
    mk := not mt and exists (select 1 from public.crm_communication_links x join public.crm_communications m on m.id = x.communication_id where x.contact_id = target and m.met is not null);   -- 085: only the record he already had was met: everything as today, and a no to emails comes across as well
    if mk then perform public.contact_take(target, false); said := jsonb_build_object('emails_no', public.met_carry_no(l.contact_id, target)); end if;   -- 085: before the newer one is archived, which changes its do not contact
    if l.property_id is not null and l.role is not null   -- 085: the line below
      and not (mt and l.source in ('lead', 'lead_person') and l.role = 'owner') then   -- 085: met_person_join has done their homes, and never opens a link a file ended
      insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, source) values (target, l.property_id, l.role, true, current_date, l.source)
      on conflict (contact_id, property_id, role) do update set is_current = true, ended_on = null;
      if not exists (select 1 from public.person_links x where x.contact_id = l.contact_id and x.property_id = l.property_id and x.role = l.role) then
        update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = l.contact_id and property_id = l.property_id and role = l.role;
      end if;
    end if;
    if not exists (select 1 from public.person_links where contact_id = l.contact_id) and not exists (select 1 from public.aml_files where contact_id = l.contact_id) then
      update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = l.contact_id;
      update public.crm_contacts set archived_at = now(), status = 'archived', notes = concat_ws(E'\n', notes, 'Joined to another record by Tim on ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY')) where id = l.contact_id;
      update public.person_links set doubt = case when contact_id <> target then doubt end, doubt_contact_id = case when contact_id <> target then target end, updated_at = now() where source = 'met' and doubt is not null and doubt_contact_id = l.contact_id;   -- 085: a meeting's question about the joined record asks about the kept one
    end if;
  else
    update public.person_links set matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = auth.jwt()->>'email', updated_at = now() where id = l.id;
  end if;
  if mt or mk then return (select to_jsonb(x) from public.person_links x where x.id = l.id) || jsonb_build_object('said', said); end if;   -- 085: with what the join has to tell him
  return (select to_jsonb(x) from public.person_links x where x.id = l.id);
end $function$;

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
   where x.doubt is not null and ((x.source = 'lead' and x.source_id = p_lead) or (x.source = 'lead_person' and x.source_id in (select lp.id from public.lead_people lp where lp.lead_id = p_lead)))   -- 085: the line below
     and not (o.archived_at is not null and exists (select 1 from public.crm_communication_links y join public.crm_communications m on m.id = y.communication_id where y.contact_id = x.contact_id and m.met is not null));   -- 085: about someone saved from a meeting
$function$;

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
      'relationship', c.relationship, 'temperature', c.temperature)   -- 085
      || case when coalesce(nullif(btrim(c.display_name), ''), nullif(btrim(c.legal_name), ''), nullif(btrim(c.preferred_name), '')) is null then jsonb_build_object('how', c.how_met, 'met_on', c.met_on,   -- 085: with no name, what he can know them by
           'place', coalesce((select p.address from public.crm_property_links x join public.properties p on p.id = x.property_id where x.contact_id = c.id and x.is_current and x.role in ('owner', 'occupier') and p.address <> '' and not public.property_is_removed(p.id) order by x.created_at desc limit 1),   -- 085
             (select m.met->>'place' from public.crm_communication_links x join public.crm_communications m on m.id = x.communication_id where x.contact_id = c.id and m.met->>'place' <> '' order by m.occurred_at desc limit 1)),   -- 085
           'number', (select m.value from public.crm_contact_methods m where m.contact_id = c.id order by (m.kind in ('mobile', 'phone')) desc, m.is_primary desc, m.created_at limit 1)) else '{}'::jsonb end   -- 085
      order by lower(c.display_name), c.id), '[]'::jsonb)   -- 085
    from public.crm_contacts c
   where c.archived_at is null and c.relationship <> 'lead'
     and (c.lead_source = 'lead' or exists (select 1 from public.leads l where l.contact_id = c.id)
          or exists (select 1 from public.crm_property_links x where x.contact_id = c.id and x.source = 'lead')   -- 085
          or exists (select 1 from public.person_links x where x.contact_id = c.id and x.source = 'met'))   -- 085: saved from a meeting
     and not (exists (select 1 from public.person_links x where x.contact_id = c.id)
              and not exists (select 1 from public.person_links x where x.contact_id = c.id and (x.property_id is null or not public.property_is_removed(x.property_id)))));
end $function$;

CREATE OR REPLACE FUNCTION public.agent_person_archive(p_contact uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.crm_contacts; src text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into c from public.crm_contacts where id = p_contact for update;
  if c.id is null then raise exception 'Person not found'; end if;
  if c.archived_at is not null then raise exception 'Already archived'; end if;
  select x.source into src from public.person_links x where x.contact_id = c.id and x.source not in ('lead', 'lead_person', 'met') order by x.created_at limit 1;   -- 085: 'met'
  if src is not null then raise exception '%', case src when 'property_people' then 'They are on a property file, so they stay' when 'agreement_people' then 'They are on an agreement, so they stay'
    when 'offer_signer' then 'They are on an offer, so they stay' when 'prelisting' then 'They are on a Questions before we meet, so they stay' when 'lawyer_link' then 'They are a lawyer on a file, so they stay'
    else 'They are on The Quiet List, so they stay' end; end if;
  if exists (select 1 from public.property_people x where x.contact_id = c.id) then raise exception 'They are on a property file, so they stay'; end if;
  if exists (select 1 from public.crm_property_links x join public.properties pr on pr.id = x.property_id where x.contact_id = c.id and x.is_current and not pr.profile_only   -- 085
    and not (x.role = 'occupier' and x.source = 'met')) then raise exception 'They are on a property file, so they stay'; end if;   -- 085: living at an address is not being on its file
  if exists (select 1 from public.aml_files x where x.contact_id = c.id) then raise exception 'They have an AML file, so they stay'; end if;
  if exists (select 1 from public.leads l where l.status = 'open' and l.became_file_at is null and (l.contact_id = c.id or l.id in (select lp.lead_id from public.lead_people lp where lp.contact_id = c.id))) then
    raise exception 'They have an open goal. Close it first'; end if;
  if exists (select 1 from public.leads l where l.status = 'open' and l.told_by_contact_id = c.id) then raise exception 'They told you about an open lead, so they stay'; end if;
  update public.crm_contacts set archived_at = now(), status = 'archived', archived_by = left(coalesce(auth.jwt()->>'email', 'agent'), 254) where id = c.id;
  return (select jsonb_build_object('id', x.id, 'archived_at', x.archived_at) from public.crm_contacts x where x.id = c.id);
end $function$;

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
revoke all on function public.met_no(uuid), public.met_name_here(text, uuid, text), public.met_carry(uuid, uuid), public.met_carry_no(uuid, uuid), public.met_join_take(uuid, uuid), public.met_person_join(uuid, uuid, uuid), public.met_file_ended(uuid, uuid), public.met_owned_at(uuid, uuid), public.met_ended_at(uuid), public.met_consent(uuid, uuid, text, date), public.met_answer(uuid), public.met_lives_end(uuid) from public, anon, authenticated;
