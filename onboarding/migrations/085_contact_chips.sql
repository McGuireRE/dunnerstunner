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
--                                  meeting) and met_tidied_at.
--   person_links                   the source check gains 'met' (source_id is the touch's id): how a possible match waits for his answer.
--   Replaced from their LIVE text (md5 of the live body, read 25 December 2026), only the lines marked 085 changed or added; same
--   signature, security, search_path and grants:
--     agent_tap_extra              ef016201de2ecf974e3e1b3e3795e410   adding a chip shows it again if it was hidden
--     agent_person_link_resolve    2e06cd85272d11d6391d5f917f541a03   knows 'met'; how they met and their yes or no to emails come across
--     lead_person_join             4e7abe2bf7289e581e7ca83c1ce9ad3e   also runs for a meeting with no lead
--     agent_people                 fb01deb5cd01d8d5a59876ede8a9a8ec   people saved from a meeting are on People
--     agent_person_archive         c7cef193fa13420bbb3bdc8367c47fe6   a meeting never stops him archiving someone
--   New, Tim's (security definer, is_agent first, closed to PUBLIC and anon): agent_tap_hide, agent_tap_rename, agent_met_save,
--     agent_met_add, agent_met_tidy, agent_met_tidied, agent_met_doubts, agent_met_about.
--   New, internal (nobody may call them): met_person_join, met_carry, met_consent, met_answer.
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
      ('lead_person_join', '4e7abe2bf7289e581e7ca83c1ce9ad3e'), ('agent_people', 'fb01deb5cd01d8d5a59876ede8a9a8ec'), ('agent_person_archive', 'c7cef193fa13420bbb3bdc8367c47fe6')) v(fn, was) loop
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
alter table public.crm_communications add column client_key text, add column met jsonb, add column met_tidied_at timestamptz;
alter table public.crm_communications add constraint crm_communications_client_key_check check (client_key is null or client_key ~ '^[A-Za-z0-9_-]{8,64}$');
alter table public.crm_communications add constraint crm_communications_met_check check (met is null or jsonb_typeof(met) = 'object');
create unique index crm_communications_client_key on public.crm_communications (client_key) where client_key is not null;
create index crm_communications_met on public.crm_communications (occurred_at desc) where met is not null;

-- ── 3. A possible match waits as "Same person?" ──────────────────────────────────────────────────────────────────────────────
alter table public.person_links drop constraint person_links_source_check;
alter table public.person_links add constraint person_links_source_check
  check (source in ('property_people', 'agreement_people', 'prelisting', 'offer_signer', 'lawyer_link', 'ql_listing', 'ql_seller_lead', 'lead', 'lead_person', 'met'));

-- how they met and their yes or no to emails, from a record being joined to the one Tim already had. Only what is missing there: how
-- they met when it has none; a yes only when it was never asked; a no always (it is never lost by joining two records).
create function public.met_carry(p_dup uuid, p_target uuid) returns void
language plpgsql security definer set search_path = public as $$
declare d public.crm_contacts; t public.crm_contacts;
begin
  select * into d from public.crm_contacts where id = p_dup; select * into t from public.crm_contacts where id = p_target;
  if d.id is null or t.id is null or d.id = t.id or t.archived_at is not null then return; end if;
  if t.how_met is null and d.how_met is not null then
    perform public.agent_contact_save(t.id, jsonb_build_object('how_met', jsonb_build_object('how', d.how_met, 'on', coalesce(d.met_on::text, ''), 'note', coalesce(d.how_met_note, ''))));
  end if;
  if (d.marketing_consent = 'opted_out' and t.marketing_consent <> 'opted_out') or (d.marketing_consent = 'opted_in' and t.marketing_consent = 'unknown') then
    perform public.agent_contact_save(t.id, jsonb_build_object('consent', jsonb_build_object('state', d.marketing_consent, 'how', coalesce(d.consent_source, ''),
      'on', coalesce((d.consent_at at time zone 'Pacific/Auckland')::date::text, ''))));
  end if;
  if d.last_contacted_at is not null then update public.crm_contacts set last_contacted_at = greatest(coalesce(last_contacted_at, d.last_contacted_at), d.last_contacted_at) where id = t.id; end if;
  -- another "Same person?" that pointed at the joined record asks about the kept one now
  update public.person_links set doubt_contact_id = t.id, updated_at = now() where doubt_contact_id = d.id and doubt is not null and contact_id <> t.id;
end $$;

CREATE OR REPLACE FUNCTION public.lead_person_join(p_lead uuid, p_dup uuid, p_target uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare d public.lead_people; t public.lead_people; l public.leads; w public.crm_profiles; gone boolean; said text; dt text := to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY');
begin
  if p_dup is null or p_target is null or p_dup = p_target then return; end if;   -- 085: p_lead is null for a meeting with no lead (met_person_join): only the part from (F1) down does anything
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
      not exists (select 1 from public.crm_profiles x where x.lead_id = p_lead) and w.profile_type = (case when l.kind = 'seller' then 'seller' else 'buyer' end) then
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

-- "Same person" on a meeting: every meeting saved on the new record goes to the person Tim already had, and where they live with it (a
-- meeting with its own question about somebody else stays, waiting). When nothing else names the new record, lead_person_join (the one
-- join) brings the rest across: tags, notes, touches, places they own, wants, files.
create function public.met_person_join(p_touch uuid, p_dup uuid, p_target uuid) returns void
language plpgsql security definer set search_path = public as $$
declare tch uuid; pid uuid;
begin
  if p_touch is null or p_dup is null or p_target is null or p_dup = p_target then return; end if;
  perform 1 from public.crm_contacts where id in (p_dup, p_target) order by id for update;
  for tch in select p_touch union select x.source_id from public.person_links x where x.source = 'met' and x.contact_id = p_dup and (x.doubt is null or x.doubt_contact_id = p_target) loop
    update public.person_links set contact_id = p_target, doubt = null, doubt_contact_id = null, updated_at = now() where source = 'met' and source_id = tch and contact_id = p_dup;
    select x.property_id into pid from public.crm_communication_links x where x.communication_id = tch and x.contact_id = p_dup and x.property_id is not null limit 1;
    update public.crm_communication_links x set contact_id = p_target where x.communication_id = tch and x.contact_id = p_dup
       and not exists (select 1 from public.crm_communication_links y where y.communication_id = tch and y.contact_id = p_target);
    if pid is not null and exists (select 1 from public.crm_property_links o where o.contact_id = p_dup and o.property_id = pid and o.role = 'occupier' and o.is_current and o.source = 'met') then
      if not exists (select 1 from public.crm_property_links o where o.contact_id = p_target and o.property_id = pid and o.role = 'owner' and o.is_current) then
        insert into public.crm_property_links as x (contact_id, property_id, role, is_current, source) values (p_target, pid, 'occupier', true, 'met')
        on conflict (contact_id, property_id, role) do update set is_current = case when x.source = 'met' then true else x.is_current end, ended_on = case when x.source = 'met' then null else x.ended_on end;
      end if;
      if not exists (select 1 from public.person_links y where y.contact_id = p_dup and y.source = 'met' and y.property_id = pid) then
        update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, (now() at time zone 'Pacific/Auckland')::date) where contact_id = p_dup and property_id = pid and role = 'occupier' and source = 'met';
      end if;
    end if;
  end loop;
  perform public.lead_person_join(null, p_dup, p_target);
end $$;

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
    elsif l.source = 'met' then perform public.met_person_join(l.source_id, l.contact_id, target);   -- 085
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
      if l.source in ('met', 'lead', 'lead_person') then perform public.met_carry(l.contact_id, target); end if;   -- 085: how they met and their yes or no to emails, where the kept record has none
    end if;
  else
    update public.person_links set matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = auth.jwt()->>'email', updated_at = now() where id = l.id;
  end if;
  return (select to_jsonb(x) from public.person_links x where x.id = l.id);
end $function$;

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
      'relationship', c.relationship, 'temperature', c.temperature) order by lower(c.display_name), c.id), '[]'::jsonb)
    from public.crm_contacts c
   where c.archived_at is null and c.relationship <> 'lead'
     and (c.lead_source = 'lead' or exists (select 1 from public.leads l where l.contact_id = c.id)
          or exists (select 1 from public.crm_property_links x where x.contact_id = c.id and x.source = 'lead')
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
  if exists (select 1 from public.crm_property_links x join public.properties pr on pr.id = x.property_id where x.contact_id = c.id and x.is_current and not pr.profile_only
    and not (x.role = 'occupier' and x.source = 'met')) then raise exception 'They are on a property file, so they stay'; end if;   -- 085: living at an address is not being on its file
  if exists (select 1 from public.aml_files x where x.contact_id = c.id) then raise exception 'They have an AML file, so they stay'; end if;
  if exists (select 1 from public.leads l where l.status = 'open' and l.became_file_at is null and (l.contact_id = c.id or l.id in (select lp.lead_id from public.lead_people lp where lp.contact_id = c.id))) then
    raise exception 'They have an open goal. Close it first'; end if;
  if exists (select 1 from public.leads l where l.status = 'open' and l.told_by_contact_id = c.id) then raise exception 'They told you about an open lead, so they stay'; end if;
  update public.crm_contacts set archived_at = now(), status = 'archived', archived_by = left(coalesce(auth.jwt()->>'email', 'agent'), 254) where id = c.id;
  return (select jsonb_build_object('id', x.id, 'archived_at', x.archived_at) from public.crm_contacts x where x.id = c.id);
end $function$;

-- ── 4. One meeting ───────────────────────────────────────────────────────────────────────────────────────────────────────────
-- "Happy to get updates": a yes, dated the day of the meeting. Never over an earlier no: not theirs, not that of the person they may be,
-- and not that of anyone holding the same number. Returns yes, already or kept_out. Nothing is sent.
create function public.met_consent(p_contact uuid, p_other uuid, p_how text, p_on date) returns text
language plpgsql security definer set search_path = public as $$
declare cur text;
begin
  select marketing_consent into cur from public.crm_contacts where id = p_contact;
  if cur = 'opted_out' or exists (select 1 from public.crm_contacts c where c.id = p_other and c.marketing_consent = 'opted_out')
     or exists (select 1 from public.crm_contact_methods a join public.crm_contact_methods b on b.value_norm = a.value_norm and b.contact_id <> a.contact_id and b.kind in ('mobile', 'phone')
                  join public.crm_contacts c on c.id = b.contact_id and c.marketing_consent = 'opted_out'
                 where a.contact_id = p_contact and a.kind in ('mobile', 'phone') and coalesce(a.value_norm, '') <> '') then return 'kept_out'; end if;
  if cur = 'opted_in' then return 'already'; end if;
  perform public.agent_contact_save(p_contact, jsonb_build_object('consent', jsonb_build_object('state', 'opted_in',
    'how', case when lower(p_how) in ('door knock', 'open home', 'event') then 'Said yes in person' else left('Said yes: ' || p_how, 200) end, 'on', p_on::text)));
  return 'yes';
end $$;

-- a meeting's answer, the same shape from a fresh save and from a repeat
create function public.met_answer(p_touch uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', m.id, 'contact_id', x.contact_id, 'lead_id', x.lead_id, 'property_id', x.property_id, 'address', nullif(p.address, ''),
      'file', p.id is not null and not coalesce(p.profile_only, false), 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'met', m.met,
      'doubt', d.doubt, 'doubt_contact', d.doubt_contact_id)
    from public.crm_communications m
    left join lateral (select y.* from public.crm_communication_links y where y.communication_id = m.id order by (y.contact_id is not null) desc, y.created_at limit 1) x on true
    left join public.crm_contacts c on c.id = x.contact_id left join public.properties p on p.id = x.property_id
    left join lateral (select z.doubt, z.doubt_contact_id from public.person_links z where z.doubt is not null and ((z.source = 'met' and z.source_id = m.id) or (z.source = 'lead' and z.source_id = x.lead_id)) limit 1) d on true
   where m.id = p_touch;
$$;

create function public.agent_met_save(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare ck text := nullif(btrim(coalesce(p->>'client_key', '')), ''); tid uuid; ts timestamptz := now(); d date;
  how text; who text; nm text; ph text; nt text; ad text; pl text; rk text; rn text; sit text[] := '{}'; t text; v text; hk text; ch text; dir text;
  might boolean; owns boolean; pid uuid; lid uuid; cid uuid; mb text; dbt text; dc uuid; r jsonb; isnew boolean := false; c public.crm_contacts; ex public.crm_property_links; lk uuid; ob jsonb;
  hn text; cons text; pot boolean := false; kf boolean := false; clash text;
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
    r := public.agent_lead_create(jsonb_strip_nulls(jsonb_build_object('kind', 'seller', 'place', pl, 'address', ad, 'property_id', p->>'property_id', 'different', p->'different',
      'came_from', left(concat_ws(', ', how, nullif(rn, '')), 200), 'source', hk, 'notes', nt, 'name', nm, 'phone', ph, 'phone_got', 'given', 'client_key', ck)));
    lid := (r->>'id')::uuid; pid := (r->>'property_id')::uuid; kf := coalesce((r->'person'->>'kept_found')::boolean, false);
    if r->'person'->>'contact_id' is null then
      -- no name and no number: the person is made anyway, so the chips have somewhere to live
      insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', '', 'lead', 'unknown', 'lead') returning id into cid;
      perform public.agent_lead_person(lid, jsonb_build_object('as', 'main', 'contact_id', cid)); isnew := true;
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
        select x.contact_id, x.matched_by, x.doubt, x.doubt_contact into cid, mb, dbt, dc from public.person_find(nm, null, null, pid, true, 'met') x;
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
  pot := owns and not might and (pid is not null or pl <> '');
  if pid is not null and not might then
    select * into ex from public.crm_property_links z where z.contact_id = cid and z.property_id = pid and z.role = 'owner';
    if owns then
      if ex.id is null or not ex.is_current then
        ob := case when ex.id is null then '{}'::jsonb else public.contact_own_state(ex.id) end;
        -- as agent_contact_owns: only a link he typed himself is opened again; one a property file ended stays ended
        insert into public.crm_property_links as y (contact_id, property_id, role, is_current, notes, source)
        values (cid, pid, 'owner', true, 'Told you when you met, ' || to_char(d, 'FMDD Mon YYYY'), 'relab_tim')
        on conflict (contact_id, property_id, role) do update set is_current = case when y.source = 'relab_tim' then true else y.is_current end, ended_on = case when y.source = 'relab_tim' then null else y.ended_on end
        returning id into lk;
        if public.contact_own_state(lk) is distinct from ob then
          perform public.contact_change_put(cid, 'owns_add', lk, case when ex.id is null then 'Owns: ' else 'What they own changed: ' end || public.contact_lbl((select address from public.properties where id = pid)), ob, public.contact_own_state(lk));
        end if;
      end if;
    elsif ex.id is null or not ex.is_current then
      insert into public.crm_property_links as y (contact_id, property_id, role, is_current, source) values (cid, pid, 'occupier', true, 'met')
      on conflict (contact_id, property_id, role) do update set is_current = case when y.source = 'met' then true else y.is_current end, ended_on = case when y.source = 'met' then null else y.ended_on end;
    end if;
  end if;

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

  return public.met_answer(tid) || jsonb_build_object('already_saved', false, 'consent', cons, 'potential_seller', pot, 'kept_found', kf, 'new_person', isnew);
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

create function public.agent_met_tidied(p_touch uuid, p_on boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m public.crm_communications;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.crm_communications set met_tidied_at = case when coalesce(p_on, true) then coalesce(met_tidied_at, now()) end where id = p_touch and met is not null returning * into m;
  if m.id is null then raise exception 'Not found'; end if;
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

-- "Same person?" from a meeting: all of them (Home), or one person's (their page), either side of the question
create function public.agent_met_doubts(p_contact uuid default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('link_id', x.id, 'contact_id', x.contact_id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'doubt', x.doubt,
      'other_id', o.id, 'other_name', coalesce(nullif(o.display_name, ''), o.legal_name, o.preferred_name, ''), 'touch', m.id, 'at', m.occurred_at, 'how', m.met->>'how',
      'place', coalesce(nullif(p.address, ''), m.met->>'place', '')) order by m.occurred_at desc), '[]'::jsonb)
    from public.person_links x join public.crm_communications m on m.id = x.source_id join public.crm_contacts c on c.id = x.contact_id and c.archived_at is null
    left join public.crm_contacts o on o.id = x.doubt_contact_id left join public.properties p on p.id = x.property_id
   where x.source = 'met' and x.doubt is not null and (p_contact is null or p_contact in (x.contact_id, x.doubt_contact_id)));
end $$;

-- what a person's page adds: where they live (never as owning it), a suburb they gave, and any "Same person?"
create function public.agent_met_about(p_contact uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return jsonb_build_object('doubts', public.agent_met_doubts(p_contact),
    'lives', (select coalesce(jsonb_agg(jsonb_build_object('property_id', p.id, 'address', p.address, 'file', not p.profile_only) order by x.created_at desc), '[]'::jsonb)
      from public.crm_property_links x join public.properties p on p.id = x.property_id where x.contact_id = p_contact and x.role = 'occupier' and x.source = 'met' and x.is_current and not public.property_is_removed(p.id)),
    'met', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'at', m.occurred_at, 'how', m.met->>'how', 'run', m.met->>'run', 'place', m.met->>'place', 'sit', m.met->'sit') order by m.occurred_at desc), '[]'::jsonb)
      from public.crm_communications m where m.met is not null and exists (select 1 from public.crm_communication_links x where x.communication_id = m.id and x.contact_id = p_contact)));
end $$;

-- ── 6. Who may call what ─────────────────────────────────────────────────────────────────────────────────────────────────────
revoke all on function public.agent_tap_hide(text, text, boolean), public.agent_tap_rename(text, text, text), public.agent_met_save(jsonb), public.agent_met_add(uuid, jsonb), public.agent_met_tidy(),
  public.agent_met_tidied(uuid, boolean), public.agent_met_doubts(uuid), public.agent_met_about(uuid) from public, anon;
grant execute on function public.agent_tap_hide(text, text, boolean), public.agent_tap_rename(text, text, text), public.agent_met_save(jsonb), public.agent_met_add(uuid, jsonb), public.agent_met_tidy(),
  public.agent_met_tidied(uuid, boolean), public.agent_met_doubts(uuid), public.agent_met_about(uuid) to authenticated;
revoke all on function public.met_carry(uuid, uuid), public.met_person_join(uuid, uuid, uuid), public.met_consent(uuid, uuid, text, date), public.met_answer(uuid) from public, anon, authenticated;
