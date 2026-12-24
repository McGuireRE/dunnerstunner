-- Rollback test for migration 085 (Contact chips, and "Edit these chips"). Run with onboarding/tests/contact-chips-rollback.js, which puts
-- the whole migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept.
-- Lower case reads as expected; CAPITALS mean something was wrong; the first line counts them. Needs Pipeline views' migration first (on
-- the local stand-in: tests/contact-chips-standin.sql). Written to run as the practice run on LIVE (once Tim says "ready", by the thread)
-- as well as locally: it only reads what is already there and writes invented rows of its own (names Rbsomething, addresses "n Rbchip
-- Street, Rbvale", numbers 021 000 07xx), all undone by the final raise. Nothing is sent. It prints labels only, never a real row.
do $t$
declare out text := ''; good int := 0; bad int := 0; j jsonb; j2 jsonb; r jsonb; n int; n2 int; x text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-chip-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  mine text[] := array['agent_tap_extra', 'agent_person_link_resolve', 'lead_person_join', 'agent_people', 'agent_person_archive', 'agent_tap_hide', 'agent_tap_rename', 'agent_met_save', 'agent_met_add',
    'agent_met_tidy', 'agent_met_tidied', 'agent_met_doubts', 'agent_met_about', 'met_person_join', 'met_carry', 'met_consent', 'met_answer'];
  fns_before text; trg_before text; pol_before text; acl_before text; comm_before text; tap_before text; con_before text; link_before text;
  pat uuid; pat2 uuid; jo uuid; own uuid; ll uuid; nb uuid; sam uuid; c1 uuid; c2 uuid; c3 uuid; t1 uuid; t2 uuid; lk uuid; pid uuid; fpid uuid; lid uuid; tl int; pr_n int; ld_n int; today date := (now() at time zone 'Pacific/Auckland')::date;
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then raise exception 'STOPPED: the signing guard is not the one expected, so nothing was run'; end if;
  if to_regprocedure('public.agent_met_save(jsonb)') is not null then raise exception 'STOPPED: 085 is already applied here'; end if;
  select md5(string_agg(p.proname || md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (mine);
  select string_agg(p.proname || coalesce(p.proacl::text, ''), ',' order by p.proname) into acl_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (mine);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into comm_before from public.crm_communications q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into tap_before from public.tap_list_extras q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into con_before from public.crm_contacts q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into link_before from public.person_links q;

  execute $mig$do $guard$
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
    update public.tap_list_extras set hidden = false, archived_at = coalesce(archived_at, now()) where list = p_list and lower(trim(item)) = lower(it) and hidden returning * into r;
  end if;
  return coalesce(to_jsonb(r), '{}'::jsonb);
end $$;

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

alter table public.crm_communications drop constraint crm_communications_channel_check;
alter table public.crm_communications add constraint crm_communications_channel_check
  check (channel in ('email', 'sms', 'call', 'meeting', 'note', 'letter', 'open_home', 'other', 'door_knock', 'direct_message', 'sighting', 'event'));
alter table public.crm_communications add column client_key text, add column met jsonb, add column met_tidied_at timestamptz;
alter table public.crm_communications add constraint crm_communications_client_key_check check (client_key is null or client_key ~ '^[A-Za-z0-9_-]{8,64}$');
alter table public.crm_communications add constraint crm_communications_met_check check (met is null or jsonb_typeof(met) = 'object');
create unique index crm_communications_client_key on public.crm_communications (client_key) where client_key is not null;
create index crm_communications_met on public.crm_communications (occurred_at desc) where met is not null;

alter table public.person_links drop constraint person_links_source_check;
alter table public.person_links add constraint person_links_source_check
  check (source in ('property_people', 'agreement_people', 'prelisting', 'offer_signer', 'lawyer_link', 'ql_listing', 'ql_seller_lead', 'lead', 'lead_person', 'met'));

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
  update public.crm_profiles set contact_id = p_target where lead_id = p_lead and contact_id = p_dup;
  if l.property_id is not null and exists (select 1 from public.crm_property_links o where o.contact_id = p_dup and o.property_id = l.property_id and o.role = 'owner' and o.is_current and o.source = 'lead') then
    insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source) values (p_target, l.property_id, 'owner', true, current_date, 'lead')
    on conflict (contact_id, property_id, role) do update set
      is_current = case when x.source = 'lead' then true else x.is_current end,
      ended_on = case when x.source = 'lead' then null else x.ended_on end;
    if not exists (select 1 from public.lead_people x join public.leads o on o.id = x.lead_id where x.contact_id = p_dup and o.property_id = l.property_id) then
      update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = p_dup and property_id = l.property_id and role = 'owner' and source = 'lead';
    end if;
  end if;
  gone := not exists (select 1 from public.person_links x where x.contact_id = p_dup) and not exists (select 1 from public.aml_files x where x.contact_id = p_dup);
  if not gone then return; end if;
  for w in select * from public.crm_profiles where contact_id = p_dup and lead_id is null loop
    if not exists (select 1 from public.crm_profiles x where x.contact_id = p_target and x.lead_id is null and x.profile_type = w.profile_type) then
      update public.crm_profiles set contact_id = p_target where id = w.id;
    elsif p_lead is not null and   -- 085: with no lead there is no goal to put it on
      not exists (select 1 from public.crm_profiles x where x.lead_id = p_lead) and w.profile_type = (case when l.kind = 'seller' then 'seller' else 'buyer' end) then
      update public.crm_profiles set contact_id = p_target, lead_id = p_lead where id = w.id;
    else
      said := concat_ws('; ', 'motivation ' || nullif(btrim(w.motivation), ''), 'timeframe ' || nullif(btrim(w.timeframe), ''), 'price hopes $' || to_char(w.price_expectation, 'FM999,999,999'),
        'price from $' || to_char(w.price_min, 'FM999,999,999'), 'price to $' || to_char(w.price_max, 'FM999,999,999'), 'areas ' || nullif(array_to_string(w.suburbs, ', '), ''),
        'bedrooms at least ' || w.bedrooms_min, 'note ' || nullif(btrim(coalesce(nullif(w.criteria->>'note', ''), w.notes, '')), ''));
      if coalesce(said, '') <> '' then
        update public.crm_contacts set notes = concat_ws(E'\n', nullif(notes, ''), 'From the record joined on ' || dt || ', what they want as a ' || w.profile_type || ': ' || rtrim(said, '. ') || '.') where id = p_target;
      end if;
    end if;
  end loop;
  update public.crm_relationships r set from_contact_id = p_target where r.from_contact_id = p_dup and r.to_contact_id <> p_target
     and not exists (select 1 from public.crm_relationships x where x.from_contact_id = p_target and x.to_contact_id = r.to_contact_id and x.relationship = r.relationship);
  update public.crm_relationships r set to_contact_id = p_target where r.to_contact_id = p_dup and r.from_contact_id <> p_target
     and not exists (select 1 from public.crm_relationships x where x.to_contact_id = p_target and x.from_contact_id = r.from_contact_id and x.relationship = r.relationship);
  update public.crm_contacts t2 set notes = concat_ws(E'\n', nullif(t2.notes, ''), 'From the record joined on ' || dt || ', their notes: ' || rtrim(btrim(d2.notes), '. ') || '.')
    from public.crm_contacts d2 where t2.id = p_target and d2.id = p_dup and coalesce(btrim(d2.notes), '') <> '';
  insert into public.crm_contact_tags (contact_id, tag_id) select p_target, x.tag_id from public.crm_contact_tags x where x.contact_id = p_dup on conflict do nothing;
  insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, notes, source)
  select p_target, x.property_id, x.role, x.is_current, x.started_on, x.ended_on, x.notes, x.source from public.crm_property_links x where x.contact_id = p_dup and x.source = 'relab_tim'
  on conflict (contact_id, property_id, role) do nothing;
  update public.crm_communication_links x set contact_id = p_target where x.contact_id = p_dup
     and not exists (select 1 from public.crm_communication_links y where y.communication_id = x.communication_id and y.contact_id = p_target
                      and coalesce(y.property_id, '00000000-0000-0000-0000-000000000000') = coalesce(x.property_id, '00000000-0000-0000-0000-000000000000') and y.role = x.role);
  update public.crm_tasks set contact_id = p_target where contact_id = p_dup;
  update public.leads set told_by_contact_id = p_target where told_by_contact_id = p_dup;
  perform set_config('app.person_join', 'on', true);   -- 063
  update public.property_documents set contact_id = p_target where contact_id = p_dup;   -- 063
  perform set_config('app.person_join', 'off', true);   -- 063
  update public.crm_contacts set custom = coalesce(custom, '{}'::jsonb) || jsonb_build_object('joined_to', p_target) where id = p_dup;
end $function$;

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
  if ck is not null then
    perform pg_advisory_xact_lock(hashtext('met-key:' || ck));
    select id into tid from public.crm_communications where client_key = ck;
    if tid is not null then return public.met_answer(tid) || jsonb_build_object('already_saved', true); end if;
  end if;
  begin   -- everything below is undone if the key turns out to be taken (the unique index is the backstop)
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
  dir := case lower(how) when 'someone told me' then 'internal' when 'spotted online' then 'internal' when 'portal enquiry' then 'in' else 'out' end;
  hn := left(concat_ws(', ', case when lower(how) in ('portal enquiry', 'someone told me') or hk = 'other' then how end, nullif(rn, '')), 200);

  if might then
    r := public.agent_lead_create(jsonb_strip_nulls(jsonb_build_object('kind', 'seller', 'place', pl, 'address', ad, 'property_id', p->>'property_id', 'different', p->'different',
      'came_from', left(concat_ws(', ', how, nullif(rn, '')), 200), 'source', hk, 'notes', nt, 'name', nm, 'phone', ph, 'phone_got', 'given', 'client_key', ck)));
    lid := (r->>'id')::uuid; pid := (r->>'property_id')::uuid; kf := coalesce((r->'person'->>'kept_found')::boolean, false);
    if r->'person'->>'contact_id' is null then
      insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', '', 'lead', 'unknown', 'lead') returning id into cid;
      perform public.agent_lead_person(lid, jsonb_build_object('as', 'main', 'contact_id', cid)); isnew := true;
    else
      cid := (r->'person'->>'contact_id')::uuid; isnew := r->'person'->>'matched_by' = 'new'; dbt := r->'person'->>'doubt'; dc := (r->'person'->>'doubt_contact')::uuid;
    end if;
    perform public.contact_take(cid, false);
  else
    if pid is null and length(ad) >= 3 then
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

  pot := owns and not might and (pid is not null or pl <> '');
  if pid is not null and not might then
    select * into ex from public.crm_property_links z where z.contact_id = cid and z.property_id = pid and z.role = 'owner';
    if owns then
      if ex.id is null or not ex.is_current then
        ob := case when ex.id is null then '{}'::jsonb else public.contact_own_state(ex.id) end;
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

  select * into c from public.crm_contacts where id = cid;
  if c.how_met is null or (isnew and c.met_on is null and c.how_met_note is null) then
    perform public.agent_contact_save(cid, jsonb_build_object('how_met', jsonb_build_object('how', hk, 'on', d::text, 'note', hn)));
  end if;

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
  select * into l from public.person_links where source = 'met' and source_id = m.id and contact_id = cid;
  if nm <> '' and l.id is not null and l.matched_by = 'new' and l.doubt is null and l.resolved_at is null then
    select x.contact_id, x.words into dc, dbt from public.lead_possible_same(cid) x;
    if dbt is not null then update public.person_links set doubt = dbt, doubt_contact_id = dc, updated_at = now() where id = l.id; end if;
  end if;
  if cons = 'ask' then cons := public.met_consent(cid, coalesce(dc, l.doubt_contact_id), m.met->>'how', (m.occurred_at at time zone 'Pacific/Auckland')::date); end if;
  return public.met_answer(m.id) || jsonb_build_object('consent', cons);
end $$;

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

revoke all on function public.agent_tap_hide(text, text, boolean), public.agent_tap_rename(text, text, text), public.agent_met_save(jsonb), public.agent_met_add(uuid, jsonb), public.agent_met_tidy(),
  public.agent_met_tidied(uuid, boolean), public.agent_met_doubts(uuid), public.agent_met_about(uuid) from public, anon;
grant execute on function public.agent_tap_hide(text, text, boolean), public.agent_tap_rename(text, text, text), public.agent_met_save(jsonb), public.agent_met_add(uuid, jsonb), public.agent_met_tidy(),
  public.agent_met_tidied(uuid, boolean), public.agent_met_doubts(uuid), public.agent_met_about(uuid) to authenticated;
revoke all on function public.met_carry(uuid, uuid), public.met_person_join(uuid, uuid, uuid), public.met_consent(uuid, uuid, text, date), public.met_answer(uuid) from public, anon, authenticated;$mig$;

  -- ── applying it changes nothing stored, and no other function, trigger or policy ──
  if coalesce(((select md5(coalesce(string_agg((to_jsonb(q) - 'client_key' - 'met' - 'met_tidied_at')::text, '|' order by q.id), '')) from public.crm_communications q) = comm_before), false) then out := out || 'no touch changed; '; good := good + 1; else bad := bad + 1; out := out || 'NO TOUCH CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg((to_jsonb(q) - 'hidden')::text, '|' order by q.id), '')) from public.tap_list_extras q) = tap_before and not exists (select 1 from public.tap_list_extras where hidden)), false) then out := out || 'no chip changed, none hidden; '; good := good + 1; else bad := bad + 1; out := out || 'NO CHIP CHANGED, NONE HIDDEN IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.crm_contacts q) = con_before), false) then out := out || 'no person changed; '; good := good + 1; else bad := bad + 1; out := out || 'NO PERSON CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.person_links q) = link_before), false) then out := out || 'no person link changed; '; good := good + 1; else bad := bad + 1; out := out || 'NO PERSON LINK CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(string_agg(p.proname || md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (mine)) = fns_before), false) then out := out || 'no other function changed; '; good := good + 1; else bad := bad + 1; out := out || 'NO OTHER FUNCTION CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) from pg_trigger where not tgisinternal) = trg_before), false) then out := out || 'no trigger changed; '; good := good + 1; else bad := bad + 1; out := out || 'NO TRIGGER CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q) = pol_before), false) then out := out || 'no policy changed; '; good := good + 1; else bad := bad + 1; out := out || 'NO POLICY CHANGED IS WRONG; '; end if;
  if coalesce(((select string_agg(p.proname || coalesce(p.proacl::text, ''), ',' order by p.proname) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('agent_tap_extra', 'agent_person_link_resolve', 'lead_person_join', 'agent_people', 'agent_person_archive')) = acl_before), false) then out := out || 'the five replaced keep their grants; '; good := good + 1; else bad := bad + 1; out := out || 'THE FIVE REPLACED KEEP THEIR GRANTS IS WRONG; '; end if;
  if coalesce(((select bool_and(p.prosecdef and p.proconfig @> array['search_path=public'] and not has_function_privilege('anon', p.oid, 'execute') and has_function_privilege('authenticated', p.oid, 'execute') = (p.proname like 'agent%')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (mine))), false) then out := out || 'every function definer, search path set, closed to anon, helpers closed to all; '; good := good + 1; else bad := bad + 1; out := out || 'EVERY FUNCTION DEFINER, SEARCH PATH SET, CLOSED TO ANON, HELPERS CLOSED TO ALL IS WRONG; '; end if;

  -- ── only Tim ──
  perform set_config('request.jwt.claims', stranger, true);
  begin perform public.agent_met_save('{"how":"Door knock","who":"Just met","name":"Rbno"}'); bad := bad + 1; out := out || 'A STRANGER SAVING A MEETING WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'a stranger saving a meeting: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A STRANGER SAVING A MEETING FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_met_tidy(); bad := bad + 1; out := out || 'A STRANGER READING TO TIDY WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'a stranger reading to tidy: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A STRANGER READING TO TIDY FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_met_tidied(gen_random_uuid(), true); bad := bad + 1; out := out || 'A STRANGER TICKING ONE OFF WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'a stranger ticking one off: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A STRANGER TICKING ONE OFF FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_met_add(gen_random_uuid(), '{}'); bad := bad + 1; out := out || 'A STRANGER ADDING A NAME WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'a stranger adding a name: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A STRANGER ADDING A NAME FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_met_doubts(); bad := bad + 1; out := out || 'A STRANGER READING THE QUESTIONS WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'a stranger reading the questions: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A STRANGER READING THE QUESTIONS FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_met_about(gen_random_uuid()); bad := bad + 1; out := out || 'A STRANGER READING ABOUT A PERSON WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'a stranger reading about a person: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A STRANGER READING ABOUT A PERSON FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_tap_hide('met_how', 'Event', true); bad := bad + 1; out := out || 'A STRANGER HIDING A CHIP WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'a stranger hiding a chip: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A STRANGER HIDING A CHIP FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_tap_rename('met_how', 'a', 'b'); bad := bad + 1; out := out || 'A STRANGER RENAMING A CHIP WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'a stranger renaming a chip: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A STRANGER RENAMING A CHIP FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  perform set_config('request.jwt.claims', agent, true);

  -- ── 1. editing the chips ──
  r := public.agent_tap_hide('rb_list', 'Rb standard', true);
  if coalesce(((r->>'hidden')::boolean and r->>'archived_at' is null), false) then out := out || 'a standard chip hidden; '; good := good + 1; else bad := bad + 1; out := out || 'A STANDARD CHIP HIDDEN IS WRONG; '; end if;
  begin perform public.agent_tap_rename('rb_list', 'Rb standard', 'Rb other'); bad := bad + 1; out := out || 'RENAMING A HIDDEN STANDARD CHIP WAS ALLOWED; '; exception when others then if position('Only a chip of your own' in sqlerrm) > 0 then out := out || 'renaming a hidden standard chip: refused; '; good := good + 1; else bad := bad + 1; out := out || 'RENAMING A HIDDEN STANDARD CHIP FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  r := public.agent_tap_hide('rb_list', ' rb  STANDARD ', false);
  if coalesce((not (r->>'hidden')::boolean and r->>'archived_at' is not null), false) then out := out || 'shown again, and not left as one of his; '; good := good + 1; else bad := bad + 1; out := out || 'SHOWN AGAIN, AND NOT LEFT AS ONE OF HIS IS WRONG; '; end if;
  begin perform public.agent_tap_rename('rb_list', 'Rb standard', 'Rb other'); bad := bad + 1; out := out || 'RENAMING A STANDARD CHIP SHOWN AGAIN WAS ALLOWED; '; exception when others then if position('Only a chip of your own' in sqlerrm) > 0 then out := out || 'renaming a standard chip shown again: refused; '; good := good + 1; else bad := bad + 1; out := out || 'RENAMING A STANDARD CHIP SHOWN AGAIN FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  perform public.agent_tap_hide('rb_list', 'Rb standard', true); r := public.agent_tap_extra('rb_list', 'Rb standard', true);
  if coalesce((not (r->>'hidden')::boolean), false) then out := out || 'adding a hidden chip shows it; '; good := good + 1; else bad := bad + 1; out := out || 'ADDING A HIDDEN CHIP SHOWS IT IS WRONG; '; end if;
  perform public.agent_tap_extra('rb_list', 'Rb club', true);
  r := public.agent_tap_rename('rb_list', 'rb club', 'Rb rowing club');
  if coalesce((r->>'item' = 'Rb rowing club' and (select archived_at is not null from public.tap_list_extras where list = 'rb_list' and item = 'Rb club') and (select count(*) = 1 from public.tap_list_extras where list = 'rb_list' and item = 'Rb rowing club' and archived_at is null)), false) then out := out || 'renamed: the old set aside, the new added; '; good := good + 1; else bad := bad + 1; out := out || 'RENAMED: THE OLD SET ASIDE, THE NEW ADDED IS WRONG; '; end if;
  r := public.agent_tap_rename('rb_list', 'Rb rowing club', 'Rb club');
  if coalesce(((select archived_at is null from public.tap_list_extras where list = 'rb_list' and item = 'Rb club') and (select count(*) = 3 from public.tap_list_extras where list = 'rb_list')), false) then out := out || 'renamed back: brought back, never a second row; '; good := good + 1; else bad := bad + 1; out := out || 'RENAMED BACK: BROUGHT BACK, NEVER A SECOND ROW IS WRONG; '; end if;
  r := public.agent_tap_rename('rb_list', 'Rb club', 'RB Club');
  if coalesce((r->>'item' = 'RB Club' and r->>'archived_at' is null), false) then out := out || 'only its capitals changed: the same chip; '; good := good + 1; else bad := bad + 1; out := out || 'ONLY ITS CAPITALS CHANGED: THE SAME CHIP IS WRONG; '; end if;
  perform public.agent_tap_extra('rb_list', 'Rb second', true); perform public.agent_tap_hide('rb_list', 'Rb standard', true);
  begin perform public.agent_tap_rename('rb_list', 'RB Club', 'rb second'); bad := bad + 1; out := out || 'RENAMING ONTO ANOTHER OF HIS WAS ALLOWED; '; exception when others then if position('You already have that chip' in sqlerrm) > 0 then out := out || 'renaming onto another of his: refused; '; good := good + 1; else bad := bad + 1; out := out || 'RENAMING ONTO ANOTHER OF HIS FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_tap_rename('rb_list', 'RB Club', 'Rb standard'); bad := bad + 1; out := out || 'RENAMING ONTO A HIDDEN STANDARD CHIP WAS ALLOWED; '; exception when others then if position('Show again' in sqlerrm) > 0 then out := out || 'renaming onto a hidden standard chip: refused; '; good := good + 1; else bad := bad + 1; out := out || 'RENAMING ONTO A HIDDEN STANDARD CHIP FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_tap_rename('rb_list', 'Rb never', 'Rb x'); bad := bad + 1; out := out || 'RENAMING A CHIP THAT IS NOT THERE WAS ALLOWED; '; exception when others then if position('Only a chip of your own' in sqlerrm) > 0 then out := out || 'renaming a chip that is not there: refused; '; good := good + 1; else bad := bad + 1; out := out || 'RENAMING A CHIP THAT IS NOT THERE FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_tap_rename('rb_list', 'RB Club', '  '); bad := bad + 1; out := out || 'AN EMPTY NEW NAME WAS ALLOWED; '; exception when others then if position('Add up to 80 characters' in sqlerrm) > 0 then out := out || 'an empty new name: refused; '; good := good + 1; else bad := bad + 1; out := out || 'AN EMPTY NEW NAME FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  perform public.agent_tap_extra('rb_list', 'Rb second', false);
  if coalesce(((select archived_at is not null and not hidden from public.tap_list_extras where list = 'rb_list' and item = 'Rb second')), false) then out := out || 'removed: set aside, not deleted; '; good := good + 1; else bad := bad + 1; out := out || 'REMOVED: SET ASIDE, NOT DELETED IS WRONG; '; end if;
  begin perform public.agent_tap_hide('met_who', 'Might  sell', true); bad := bad + 1; out := out || 'HIDING MIGHT SELL WAS ALLOWED; '; exception when others then if position('so it stays' in sqlerrm) > 0 then out := out || 'hiding might sell: refused; '; good := good + 1; else bad := bad + 1; out := out || 'HIDING MIGHT SELL FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_tap_hide('met_who', 'buyer', true); bad := bad + 1; out := out || 'HIDING BUYER WAS ALLOWED; '; exception when others then if position('so it stays' in sqlerrm) > 0 then out := out || 'hiding buyer: refused; '; good := good + 1; else bad := bad + 1; out := out || 'HIDING BUYER FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_tap_hide('Bad List', 'x', true); bad := bad + 1; out := out || 'A LIST THAT IS NOT ONE WAS ALLOWED; '; exception when others then if position('Not a list' in sqlerrm) > 0 then out := out || 'a list that is not one: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A LIST THAT IS NOT ONE FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;

  -- ── 2. what a meeting needs ──
  begin perform public.agent_met_save('{"who":"Just met","name":"Rbno"}'); bad := bad + 1; out := out || 'NO HOW WAS ALLOWED; '; exception when others then if position('Tap how you met' in sqlerrm) > 0 then out := out || 'no how: refused; '; good := good + 1; else bad := bad + 1; out := out || 'NO HOW FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_met_save('{"how":"Door knock","name":"Rbno"}'); bad := bad + 1; out := out || 'NO WHO WAS ALLOWED; '; exception when others then if position('Tap who they are' in sqlerrm) > 0 then out := out || 'no who: refused; '; good := good + 1; else bad := bad + 1; out := out || 'NO WHO FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_met_save('{"how":"Door knock","who":"Just met","sit":["Call back"]}'); bad := bad + 1; out := out || 'CHIPS AND NOTHING ELSE WAS ALLOWED; '; exception when others then if position('Add a name, a number' in sqlerrm) > 0 then out := out || 'chips and nothing else: refused; '; good := good + 1; else bad := bad + 1; out := out || 'CHIPS AND NOTHING ELSE FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_met_save('{"how":"Door knock","who":"Just met","name":"Rbno","client_key":"no"}'); bad := bad + 1; out := out || 'A BAD KEY WAS ALLOWED; '; exception when others then if position('That capture key' in sqlerrm) > 0 then out := out || 'a bad key: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A BAD KEY FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_met_save('{"how":"Door knock","who":"Just met","name":"Rbno","phone":"12"}'); bad := bad + 1; out := out || 'A PHONE THAT IS NOT ONE WAS ALLOWED; '; exception when others then if position('Check the phone' in sqlerrm) > 0 then out := out || 'a phone that is not one: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A PHONE THAT IS NOT ONE FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Just met', 'name', 'Rbno', 'at', now() + interval '3 days')); bad := bad + 1; out := out || 'A MEETING TO COME WAS ALLOWED; '; exception when others then if position('in the future' in sqlerrm) > 0 then out := out || 'a meeting to come: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A MEETING TO COME FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_met_save('{"how":"Door knock","who":"Just met","name":"Rbno","property_id":"00000000-0000-0000-0000-000000000009"}'); bad := bad + 1; out := out || 'A PLACE NOT THERE WAS ALLOWED; '; exception when others then if position('Property not found' in sqlerrm) > 0 then out := out || 'a place not there: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A PLACE NOT THERE FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_met_save('[]'); bad := bad + 1; out := out || 'NOT A MEETING WAS ALLOWED; '; exception when others then if position('Nothing to save' in sqlerrm) > 0 then out := out || 'not a meeting: refused; '; good := good + 1; else bad := bad + 1; out := out || 'NOT A MEETING FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;

  -- ── 3. a neighbour at a door: a person, never a lead ──
  select count(*) into ld_n from public.leads; select count(*) into tl from public.property_timelines; select count(*) into pr_n from public.properties;
  r := public.agent_met_save(jsonb_build_object('client_key', 'rb-chip-key-1', 'how', 'Door knock', 'who', 'Neighbour', 'sit', jsonb_build_array('Not selling now', 'Happy to get updates', 'not SELLING now'), 'run', jsonb_build_object('kind', 'door', 'name', 'Rbchip Street, Rbvale'),
    'street', 'Rbchip Street, Rbvale', 'address', '14 Rbchip Street, Rbvale', 'owns', true, 'name', 'Rbpat', 'phone', '021 000 0701', 'note', 'Friendly dog', 'at', now() - interval '1 hour'));
  pat := (r->>'contact_id')::uuid; t1 := (r->>'id')::uuid; pid := (r->>'property_id')::uuid;
  if coalesce(((select count(*) from public.leads) = ld_n and r->>'lead_id' is null), false) then out := out || 'no lead made; '; good := good + 1; else bad := bad + 1; out := out || 'NO LEAD MADE IS WRONG; '; end if;
  if coalesce(((select count(*) from public.property_timelines) = tl), false) then out := out || 'no timeline started; '; good := good + 1; else bad := bad + 1; out := out || 'NO TIMELINE STARTED IS WRONG; '; end if;
  if coalesce(((select count(*) from public.properties) = pr_n + 1 and (select profile_only from public.properties where id = pid) and not (r->>'file')::boolean), false) then out := out || 'one place, a profile only, never a file; '; good := good + 1; else bad := bad + 1; out := out || 'ONE PLACE, A PROFILE ONLY, NEVER A FILE IS WRONG; '; end if;
  if coalesce(((select relationship = 'contact' and temperature = 'dormant' and lead_source = 'met' and display_name = 'Rbpat' and legal_name is null from public.crm_contacts where id = pat)), false) then out := out || 'a contact, dormant, by the name he typed; '; good := good + 1; else bad := bad + 1; out := out || 'A CONTACT, DORMANT, BY THE NAME HE TYPED IS WRONG; '; end if;
  if coalesce(((select kind = 'mobile' and got = 'given' and is_primary from public.crm_contact_methods where contact_id = pat)), false) then out := out || 'the number given; '; good := good + 1; else bad := bad + 1; out := out || 'THE NUMBER GIVEN IS WRONG; '; end if;
  if coalesce(((select role = 'owner' and is_current and source = 'relab_tim' from public.crm_property_links where contact_id = pat) and (r->>'potential_seller')::boolean), false) then out := out || 'they own it: an owner link and a potential seller; '; good := good + 1; else bad := bad + 1; out := out || 'THEY OWN IT: AN OWNER LINK AND A POTENTIAL SELLER IS WRONG; '; end if;
  if coalesce(((select string_agg(k.name, ', ' order by lower(k.name)) from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = pat) = 'Happy to get updates, Neighbour, Not selling now, Potential seller'), false) then out := out || 'every chip a tag, once; '; good := good + 1; else bad := bad + 1; out := out || 'EVERY CHIP A TAG, ONCE IS WRONG; '; end if;
  if coalesce(((select how_met = 'door_knocking' and met_on = ((now() - interval '1 hour') at time zone 'Pacific/Auckland')::date and how_met_note = 'Rbchip Street, Rbvale' from public.crm_contacts where id = pat)), false) then out := out || 'how they met, the day and the run; '; good := good + 1; else bad := bad + 1; out := out || 'HOW THEY MET, THE DAY AND THE RUN IS WRONG; '; end if;
  if coalesce(((select marketing_consent = 'opted_in' and consent_source = 'Said yes in person' and consent_at is not null from public.crm_contacts where id = pat) and r->>'consent' = 'yes'), false) then out := out || 'their yes to updates, dated; '; good := good + 1; else bad := bad + 1; out := out || 'THEIR YES TO UPDATES, DATED IS WRONG; '; end if;
  if coalesce(((select count(*) from public.crm_contact_changes where contact_id = pat and what in ('how_met', 'consent', 'owns_add')) = 3), false) then out := out || 'each kept as a change; '; good := good + 1; else bad := bad + 1; out := out || 'EACH KEPT AS A CHANGE IS WRONG; '; end if;
  if coalesce(((select channel = 'door_knock' and direction = 'out' and client_key = 'rb-chip-key-1' and source = 'met' and summary = 'Rbchip Street, Rbvale · Friendly dog' and met = jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'sit', jsonb_build_array('Not selling now', 'Happy to get updates'), 'run', 'Rbchip Street, Rbvale', 'run_kind', 'door', 'street', 'Rbchip Street, Rbvale', 'owns', true) from public.crm_communications where id = t1)), false) then out := out || 'one touch with the chips as tapped; '; good := good + 1; else bad := bad + 1; out := out || 'ONE TOUCH WITH THE CHIPS AS TAPPED IS WRONG; '; end if;
  if coalesce(((select count(*) = 1 and bool_and(contact_id = pat and property_id = pid and lead_id is null) from public.crm_communication_links where communication_id = t1)), false) then out := out || 'the touch on the person and the place; '; good := good + 1; else bad := bad + 1; out := out || 'THE TOUCH ON THE PERSON AND THE PLACE IS WRONG; '; end if;
  if coalesce(((select last_contacted_at is not null from public.crm_contacts where id = pat)), false) then out := out || 'last in touch moved; '; good := good + 1; else bad := bad + 1; out := out || 'LAST IN TOUCH MOVED IS WRONG; '; end if;
  if coalesce((exists (select 1 from jsonb_array_elements(public.agent_people()) q where q->>'id' = pat::text)), false) then out := out || 'on people; '; good := good + 1; else bad := bad + 1; out := out || 'ON PEOPLE IS WRONG; '; end if;
  if coalesce(((select count(*) = 1 from jsonb_array_elements(public.agent_person_get(pat)->'touches'))), false) then out := out || 'on their own page; '; good := good + 1; else bad := bad + 1; out := out || 'ON THEIR OWN PAGE IS WRONG; '; end if;
  -- the same meeting sent again
  j := public.agent_met_save(jsonb_build_object('client_key', 'rb-chip-key-1', 'how', 'Event', 'who', 'Buyer', 'name', 'Rbsomeone else'));
  if coalesce(((j->>'already_saved')::boolean and j->>'id' = t1::text and j->>'contact_id' = pat::text and (select count(*) from public.crm_communications where client_key = 'rb-chip-key-1') = 1 and not exists (select 1 from public.crm_contacts where display_name = 'Rbsomeone else')), false) then out := out || 'sent twice, saved once; '; good := good + 1; else bad := bad + 1; out := out || 'SENT TWICE, SAVED ONCE IS WRONG; '; end if;

  -- ── 4. the address matching is quick capture's ──
  begin perform public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rbno","address":"14 Rbchip St, Rbvale"}'); bad := bad + 1; out := out || 'AN ADDRESS WRITTEN ANOTHER WAY WAS ALLOWED; '; exception when others then if position('That address looks like one on record as "14 Rbchip Street, Rbvale". Choose it, or say it is a different property' in sqlerrm) > 0 then out := out || 'an address written another way: refused; '; good := good + 1; else bad := bad + 1; out := out || 'AN ADDRESS WRITTEN ANOTHER WAY FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rbjo', 'property_id', pid)); jo := (r->>'contact_id')::uuid;
  if coalesce((r->>'property_id' = pid::text and (select role = 'occupier' and is_current and source = 'met' from public.crm_property_links where contact_id = jo)), false) then out := out || 'same place chosen: they live there, not owners; '; good := good + 1; else bad := bad + 1; out := out || 'SAME PLACE CHOSEN: THEY LIVE THERE, NOT OWNERS IS WRONG; '; end if;
  if coalesce((not exists (select 1 from jsonb_array_elements(public.agent_person_get(jo)->'owns')) and public.agent_met_about(jo)->'lives'->0->>'address' = '14 Rbchip Street, Rbvale'), false) then out := out || 'living there never reads as owning; '; good := good + 1; else bad := bad + 1; out := out || 'LIVING THERE NEVER READS AS OWNING IS WRONG; '; end if;
  if coalesce(((select count(*) from public.properties) = pr_n + 1), false) then out := out || 'one record of the place; '; good := good + 1; else bad := bad + 1; out := out || 'ONE RECORD OF THE PLACE IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rbdiff","address":"14 Rbchip St, Rbvale","different":true}');
  if coalesce(((select count(*) from public.properties) = pr_n + 2), false) then out := out || 'a different property when he says so; '; good := good + 1; else bad := bad + 1; out := out || 'A DIFFERENT PROPERTY WHEN HE SAYS SO IS WRONG; '; end if;
  -- the same name at the same address is the same person, and nothing about them is changed but what is new
  r := public.agent_met_save(jsonb_build_object('how', 'Phone call', 'who', 'Just met', 'name', 'rbpat', 'phone', '03 000 0702', 'address', '14 Rbchip Street, Rbvale'));
  if coalesce((r->>'contact_id' = pat::text and not (r->>'new_person')::boolean and (select count(*) = 2 from public.crm_contact_methods where contact_id = pat)), false) then out := out || 'met again at the same address: the same person, the new number added; '; good := good + 1; else bad := bad + 1; out := out || 'MET AGAIN AT THE SAME ADDRESS: THE SAME PERSON, THE NEW NUMBER ADDED IS WRONG; '; end if;
  if coalesce(((select how_met = 'door_knocking' from public.crm_contacts where id = pat) and (select channel = 'call' from public.crm_communications where id = (r->>'id')::uuid)), false) then out := out || 'how they met stays the first; '; good := good + 1; else bad := bad + 1; out := out || 'HOW THEY MET STAYS THE FIRST IS WRONG; '; end if;
  if coalesce(((select is_current from public.crm_property_links where contact_id = pat and role = 'owner') and not exists (select 1 from public.crm_property_links where contact_id = pat and role = 'occupier')), false) then out := out || 'still the owner, not turned into someone living there; '; good := good + 1; else bad := bad + 1; out := out || 'STILL THE OWNER, NOT TURNED INTO SOMEONE LIVING THERE IS WRONG; '; end if;

  -- ── 5. a suburb only, a buyer, an event ──
  select count(*) into pr_n from public.properties;
  r := public.agent_met_save('{"how":"Event","who":"Buyer","sit":["Watching the market"],"run":{"kind":"event","name":"Rb School Fair"},"address":"Rbvale, a do-up","name":"Rbsam","phone":"021 000 0703"}');
  c1 := (r->>'contact_id')::uuid; sam := c1;
  if coalesce(((select count(*) from public.properties) = pr_n and r->>'property_id' is null and r->'met'->>'place' = 'Rbvale, a do-up'), false) then out := out || 'a suburb is kept as a place, never a property; '; good := good + 1; else bad := bad + 1; out := out || 'A SUBURB IS KEPT AS A PLACE, NEVER A PROPERTY IS WRONG; '; end if;
  if coalesce(((select count(*) from public.leads) = ld_n and (select relationship = 'contact' from public.crm_contacts where id = c1)), false) then out := out || 'a buyer is a person, never a lead; '; good := good + 1; else bad := bad + 1; out := out || 'A BUYER IS A PERSON, NEVER A LEAD IS WRONG; '; end if;
  if coalesce(((select channel = 'event' and summary = 'Rb School Fair' from public.crm_communications where id = (r->>'id')::uuid) and (select how_met = 'event' and how_met_note = 'Rb School Fair' from public.crm_contacts where id = c1)), false) then out := out || 'an event touch, with its name; '; good := good + 1; else bad := bad + 1; out := out || 'AN EVENT TOUCH, WITH ITS NAME IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rbtam","place":"Rbvale","owns":true}');
  if coalesce(((r->>'potential_seller')::boolean and r->>'property_id' is null and (select count(*) from public.properties) = pr_n), false) then out := out || 'owns a home known only by suburb: a potential seller, no property made; '; good := good + 1; else bad := bad + 1; out := out || 'OWNS A HOME KNOWN ONLY BY SUBURB: A POTENTIAL SELLER, NO PROPERTY MADE IS WRONG; '; end if;
  -- his own chips
  r := public.agent_met_save(jsonb_build_object('how', 'Rb rowing club', 'who', 'Rb crew', 'sit', jsonb_build_array(repeat('long ', 10) || 'chip'), 'name', 'Rbrow'));
  if coalesce(((select how_met = 'other' and how_met_note = 'Rb rowing club' and relationship = 'contact' from public.crm_contacts where id = (r->>'contact_id')::uuid) and (select channel = 'other' and summary = 'Rb rowing club' from public.crm_communications where id = (r->>'id')::uuid)), false) then out := out || 'his own chips: other, with his words, and just met; '; good := good + 1; else bad := bad + 1; out := out || 'HIS OWN CHIPS: OTHER, WITH HIS WORDS, AND JUST MET IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Someone told me","who":"Just met","note":"Rb owner at the corner shop"}');
  if coalesce(((select last_contacted_at is null and how_met = 'referral' and how_met_note = 'Someone told me' from public.crm_contacts where id = (r->>'contact_id')::uuid) and (select direction = 'internal' from public.crm_communications where id = (r->>'id')::uuid)), false) then out := out || 'someone told me is not a talk with them; '; good := good + 1; else bad := bad + 1; out := out || 'SOMEONE TOLD ME IS NOT A TALK WITH THEM IS WRONG; '; end if;

  -- ── 6. might sell: a lead, by quick capture's function ──
  r := public.agent_met_save('{"client_key":"rb-chip-key-2","how":"Door knock","who":"Might sell","sit":["In a year or two","Downsizing"],"run":{"kind":"door","name":"Rbchip Street, Rbvale"},"address":"22 Rbchip Street, Rbvale","owns":true}');
  lid := (r->>'lead_id')::uuid; c2 := (r->>'contact_id')::uuid; t2 := (r->>'id')::uuid;
  if coalesce(((select kind = 'seller' and status = 'open' and contact_id = c2 and came_from = 'Door knock, Rbchip Street, Rbvale' and client_key = 'rb-chip-key-2' from public.leads where id = lid) and (select count(*) from public.leads) = ld_n + 1), false) then out := out || 'a seller lead, saying where it came from; '; good := good + 1; else bad := bad + 1; out := out || 'A SELLER LEAD, SAYING WHERE IT CAME FROM IS WRONG; '; end if;
  if coalesce(((select relationship = 'lead' and display_name = '' and how_met = 'door_knocking' and how_met_note = 'Rbchip Street, Rbvale' from public.crm_contacts where id = c2) and exists (select 1 from public.lead_people where lead_id = lid and contact_id = c2 and connect_first)), false) then out := out || 'a person on it even with no name; '; good := good + 1; else bad := bad + 1; out := out || 'A PERSON ON IT EVEN WITH NO NAME IS WRONG; '; end if;
  if coalesce(((select count(*) from public.crm_contact_tags where contact_id = c2) = 3 and (select lead_id = lid and contact_id = c2 and property_id is not null from public.crm_communication_links where communication_id = t2)), false) then out := out || 'its chips as tags, its touch on the lead; '; good := good + 1; else bad := bad + 1; out := out || 'ITS CHIPS AS TAGS, ITS TOUCH ON THE LEAD IS WRONG; '; end if;
  if coalesce((exists (select 1 from jsonb_array_elements(public.agent_lead_get(lid)->'touches') q where q->>'id' = t2::text)), false) then out := out || 'the touch shows on the lead; '; good := good + 1; else bad := bad + 1; out := out || 'THE TOUCH SHOWS ON THE LEAD IS WRONG; '; end if;
  j := public.agent_met_save('{"client_key":"rb-chip-key-2","how":"Door knock","who":"Might sell","address":"22 Rbchip Street, Rbvale"}');
  if coalesce(((j->>'already_saved')::boolean and j->>'lead_id' = lid::text and (select count(*) from public.leads) = ld_n + 1), false) then out := out || 'the lead sent twice, saved once; '; good := good + 1; else bad := bad + 1; out := out || 'THE LEAD SENT TWICE, SAVED ONCE IS WRONG; '; end if;
  begin perform public.agent_met_save('{"how":"Door knock","who":"Might sell","address":"22 Rbchip St, Rbvale"}'); bad := bad + 1; out := out || 'MIGHT SELL AT AN ADDRESS WRITTEN ANOTHER WAY WAS ALLOWED; '; exception when others then if position('That address looks like one on record as' in sqlerrm) > 0 then out := out || 'might sell at an address written another way: refused; '; good := good + 1; else bad := bad + 1; out := out || 'MIGHT SELL AT AN ADDRESS WRITTEN ANOTHER WAY FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  if coalesce(((select temperature = 'dormant' from public.crm_contacts where id = c2)), false) then out := out || 'temperature left to him; '; good := good + 1; else bad := bad + 1; out := out || 'TEMPERATURE LEFT TO HIM IS WRONG; '; end if;

  -- ── 7. a possible match waits; both answers work ──
  r := public.agent_met_save('{"client_key":"rb-chip-key-3","how":"Event","who":"Just met","sit":["Call back"],"name":"Rbpat","phone":"0210000701","address":"3 Rbchip Lane, Rbvale","note":"Rb met twice"}');
  pat2 := (r->>'contact_id')::uuid;
  if coalesce((pat2 <> pat and r->>'doubt' like 'Same name and the same number%' and r->>'doubt_contact' = pat::text), false) then out := out || 'the same name and number elsewhere: a new person, and a question; '; good := good + 1; else bad := bad + 1; out := out || 'THE SAME NAME AND NUMBER ELSEWHERE: A NEW PERSON, AND A QUESTION IS WRONG; '; end if;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  if coalesce(((select q->>'link_id' = lk::text and q->>'other_id' = pat::text and q->>'place' = '3 Rbchip Lane, Rbvale' from jsonb_array_elements(public.agent_met_doubts()) q where q->>'link_id' = lk::text)), false) then out := out || 'the question shows on home; '; good := good + 1; else bad := bad + 1; out := out || 'THE QUESTION SHOWS ON HOME IS WRONG; '; end if;
  if coalesce((jsonb_array_length(public.agent_met_about(pat)->'doubts') = 1 and jsonb_array_length(public.agent_met_about(pat2)->'doubts') = 1), false) then out := out || 'and on both people; '; good := good + 1; else bad := bad + 1; out := out || 'AND ON BOTH PEOPLE IS WRONG; '; end if;
  update public.crm_contacts set how_met = null, met_on = null, how_met_note = null, marketing_consent = 'unknown', consent_source = null, consent_at = null where id = pat;
  update public.crm_contacts set marketing_consent = 'opted_in', consent_source = 'Said yes in person', consent_at = now() where id = pat2;
  perform public.agent_person_link_resolve(lk, true);
  if coalesce(((select archived_at is not null and custom->>'joined_to' = pat::text from public.crm_contacts where id = pat2) and (select doubt is null and contact_id = pat from public.person_links where id = lk)), false) then out := out || 'same person: joined, the new record archived; '; good := good + 1; else bad := bad + 1; out := out || 'SAME PERSON: JOINED, THE NEW RECORD ARCHIVED IS WRONG; '; end if;
  if coalesce(((select contact_id = pat from public.crm_communication_links where communication_id = (r->>'id')::uuid) and exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = pat and k.name = 'Call back')), false) then out := out || 'its touch and tags came across; '; good := good + 1; else bad := bad + 1; out := out || 'ITS TOUCH AND TAGS CAME ACROSS IS WRONG; '; end if;
  if coalesce((exists (select 1 from public.crm_property_links z join public.properties p on p.id = z.property_id where z.contact_id = pat and z.role = 'occupier' and z.is_current and p.address = '3 Rbchip Lane, Rbvale') and not exists (select 1 from public.crm_property_links where contact_id = pat2 and is_current)), false) then out := out || 'where they live came across; '; good := good + 1; else bad := bad + 1; out := out || 'WHERE THEY LIVE CAME ACROSS IS WRONG; '; end if;
  if coalesce(((select how_met = 'event' and marketing_consent = 'opted_in' from public.crm_contacts where id = pat)), false) then out := out || 'how they met and their yes came across, where there was none; '; good := good + 1; else bad := bad + 1; out := out || 'HOW THEY MET AND THEIR YES CAME ACROSS, WHERE THERE WAS NONE IS WRONG; '; end if;
  if coalesce((public.agent_met_save('{"client_key":"rb-chip-key-3","how":"Event","who":"Just met"}')->>'contact_id' = pat::text), false) then out := out || 'sent again after joining: the kept person; '; good := good + 1; else bad := bad + 1; out := out || 'SENT AGAIN AFTER JOINING: THE KEPT PERSON IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rbpat","phone":"0210000701"}'); c3 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  perform public.agent_person_link_resolve(lk, false);
  if coalesce(((select archived_at is null from public.crm_contacts where id = c3) and (select doubt is null and matched_by = 'tim' from public.person_links where id = lk) and not exists (select 1 from jsonb_array_elements(public.agent_met_doubts()) q where q->>'link_id' = lk::text)), false) then out := out || 'someone else: both kept, the question gone; '; good := good + 1; else bad := bad + 1; out := out || 'SOMEONE ELSE: BOTH KEPT, THE QUESTION GONE IS WRONG; '; end if;

  -- met again before he answers: every meeting on the new record goes with it, and no second record of them is left behind
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rbtwo","phone":"021 000 0705"}'); c1 := (r->>'contact_id')::uuid;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rbtwo","phone":"021 000 0705","address":"5 Rbchip Lane, Rbvale"}'); pat2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  perform public.agent_met_save('{"how":"Phone call","who":"Neighbour","name":"Rbtwo","address":"5 Rbchip Lane, Rbvale"}');
  perform public.agent_person_link_resolve(lk, true);
  if coalesce(((select count(*) = 3 from public.crm_communication_links where contact_id = c1) and (select archived_at is not null from public.crm_contacts where id = pat2) and not exists (select 1 from public.person_links where contact_id = pat2)), false) then out := out || 'met again before answering: all of it joined; '; good := good + 1; else bad := bad + 1; out := out || 'MET AGAIN BEFORE ANSWERING: ALL OF IT JOINED IS WRONG; '; end if;

  -- a lead's own "Same person" works as before, and takes how they met and the chips with it
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","sit":["Downsizing"],"name":"Rbtwo","phone":"021 000 0705","address":"6 Rbchip Lane, Rbvale"}'); pat2 := (r->>'contact_id')::uuid;
  if coalesce((r->>'doubt_contact' = c1::text and not exists (select 1 from public.person_links where source = 'met' and source_id = (r->>'id')::uuid)), false) then out := out || 'might sell: the question waits on the lead, as today; '; good := good + 1; else bad := bad + 1; out := out || 'MIGHT SELL: THE QUESTION WAITS ON THE LEAD, AS TODAY IS WRONG; '; end if;
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'lead_id')::uuid; perform public.agent_person_link_resolve(lk, true);
  if coalesce(((select archived_at is not null from public.crm_contacts where id = pat2) and (select contact_id = c1 from public.leads where id = (r->>'lead_id')::uuid) and (select contact_id = c1 from public.crm_communication_links where communication_id = (r->>'id')::uuid) and exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = c1 and k.name = 'Downsizing')), false) then out := out || 'its lead, touch and chips joined; '; good := good + 1; else bad := bad + 1; out := out || 'ITS LEAD, TOUCH AND CHIPS JOINED IS WRONG; '; end if;

  -- ── 8. an earlier no is never overwritten ──
  perform public.agent_contact_save(jo, '{"consent":{"state":"opted_out","how":"Rb asked to stop"}}');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'sit', jsonb_build_array('Happy to get updates'), 'name', 'Rbjo', 'property_id', pid, 'phone', '021 000 0704'));
  if coalesce((r->>'contact_id' = jo::text and r->>'consent' = 'kept_out' and (select marketing_consent = 'opted_out' from public.crm_contacts where id = jo)), false) then out := out || 'their own no stands, and the answer says so; '; good := good + 1; else bad := bad + 1; out := out || 'THEIR OWN NO STANDS, AND THE ANSWER SAYS SO IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Event","who":"Just met","sit":["Happy to get updates"],"name":"Rbother","phone":"021 000 0704"}');
  if coalesce((r->>'consent' = 'kept_out' and (select marketing_consent = 'unknown' from public.crm_contacts where id = (r->>'contact_id')::uuid)), false) then out := out || 'and on the same number under another name; '; good := good + 1; else bad := bad + 1; out := out || 'AND ON THE SAME NUMBER UNDER ANOTHER NAME IS WRONG; '; end if;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid; perform public.agent_person_link_resolve(lk, true);
  if coalesce(((select marketing_consent = 'opted_out' from public.crm_contacts where id = jo)), false) then out := out || 'joining keeps the no; '; good := good + 1; else bad := bad + 1; out := out || 'JOINING KEEPS THE NO IS WRONG; '; end if;

  -- ── 9. to tidy ──
  j := public.agent_met_tidy();
  if coalesce(((select (q->>'needs_name')::boolean and not (q->>'needs_sit')::boolean and q->>'lead_id' = lid::text and q->>'who' = 'Might sell' and q->>'place' = '22 Rbchip Street, Rbvale' from jsonb_array_elements(j) q where q->>'contact_id' = c2::text)), false) then out := out || 'no name: to tidy, on leads; '; good := good + 1; else bad := bad + 1; out := out || 'NO NAME: TO TIDY, ON LEADS IS WRONG; '; end if;
  if coalesce(((select not (q->>'needs_name')::boolean and (q->>'needs_sit')::boolean from jsonb_array_elements(j) q where q->>'contact_id' = c3::text)), false) then out := out || 'nothing on where things stand: to tidy; '; good := good + 1; else bad := bad + 1; out := out || 'NOTHING ON WHERE THINGS STAND: TO TIDY IS WRONG; '; end if;
  if coalesce((not exists (select 1 from jsonb_array_elements(j) q where q->>'contact_id' in (sam::text, pat2::text))), false) then out := out || 'no gap, or joined: not to tidy; '; good := good + 1; else bad := bad + 1; out := out || 'NO GAP, OR JOINED: NOT TO TIDY IS WRONG; '; end if;
  r := public.agent_met_add(t2, '{"name":"  Rbviv  ","sit":["Happy to get updates"]}');
  if coalesce(((select display_name = 'Rbviv' and marketing_consent = 'opted_in' from public.crm_contacts where id = c2) and r->>'consent' = 'yes' and not exists (select 1 from jsonb_array_elements(public.agent_met_tidy()) q where q->>'contact_id' = c2::text)), false) then out := out || 'a name and a chip added: tidied; '; good := good + 1; else bad := bad + 1; out := out || 'A NAME AND A CHIP ADDED: TIDIED IS WRONG; '; end if;
  if coalesce(((select met->'sit' = '["In a year or two", "Downsizing"]'::jsonb from public.crm_communications where id = t2)), false) then out := out || 'what was tapped at the door stays as it was; '; good := good + 1; else bad := bad + 1; out := out || 'WHAT WAS TAPPED AT THE DOOR STAYS AS IT WAS IS WRONG; '; end if;
  select m.id into t1 from public.crm_communications m join public.crm_communication_links y on y.communication_id = m.id where y.contact_id = c3;
  perform public.agent_met_tidied(t1, true);
  if coalesce((not exists (select 1 from jsonb_array_elements(public.agent_met_tidy()) q where q->>'contact_id' = c3::text)), false) then out := out || 'done: off the list; '; good := good + 1; else bad := bad + 1; out := out || 'DONE: OFF THE LIST IS WRONG; '; end if;
  perform public.agent_met_tidied(t1, false);
  if coalesce((exists (select 1 from jsonb_array_elements(public.agent_met_tidy()) q where q->>'contact_id' = c3::text)), false) then out := out || 'and back; '; good := good + 1; else bad := bad + 1; out := out || 'AND BACK IS WRONG; '; end if;
  update public.crm_communications set occurred_at = now() - interval '31 days' where id = t1;
  if coalesce((not exists (select 1 from jsonb_array_elements(public.agent_met_tidy()) q where q->>'contact_id' = c3::text)), false) then out := out || 'after 30 days it rests; '; good := good + 1; else bad := bad + 1; out := out || 'AFTER 30 DAYS IT RESTS IS WRONG; '; end if;
  begin perform public.agent_met_tidied(gen_random_uuid(), true); bad := bad + 1; out := out || 'TICKING ONE THAT IS NOT THERE WAS ALLOWED; '; exception when others then if position('Not found' in sqlerrm) > 0 then out := out || 'ticking one that is not there: refused; '; good := good + 1; else bad := bad + 1; out := out || 'TICKING ONE THAT IS NOT THERE FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_met_add(t2, '{"name":" "}'); bad := bad + 1; out := out || 'ADDING NOTHING WAS ALLOWED; '; exception when others then if position('Nothing to save' in sqlerrm) > 0 then out := out || 'adding nothing: refused; '; good := good + 1; else bad := bad + 1; out := out || 'ADDING NOTHING FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  -- a name added at the desk may be someone he already had
  r := public.agent_met_save('{"how":"Door knock","who":"Just met","phone":"021 000 0709"}'); r := public.agent_met_add((r->>'id')::uuid, '{"name":"Rbsam"}');
  if coalesce((r->>'doubt' like 'Same name as Rbsam%' and r->>'doubt_contact' = sam::text), false) then out := out || 'a name added later is asked about too; '; good := good + 1; else bad := bad + 1; out := out || 'A NAME ADDED LATER IS ASKED ABOUT TOO IS WRONG; '; end if;

  -- ── 10. making them a lead, archiving, and a file ──
  j := public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'contact_id', sam, 'place', 'Rbvale'));
  if coalesce(((select relationship = 'contact' from public.crm_contacts where id = sam) and (select contact_id = sam from public.leads where id = (j->>'id')::uuid)), false) then out := out || 'one tap makes them a lead later, and they stay a contact; '; good := good + 1; else bad := bad + 1; out := out || 'ONE TAP MAKES THEM A LEAD LATER, AND THEY STAY A CONTACT IS WRONG; '; end if;
  perform public.agent_person_archive(c3);
  if coalesce(((select archived_at is not null from public.crm_contacts where id = c3)), false) then out := out || 'someone met can be archived; '; good := good + 1; else bad := bad + 1; out := out || 'SOMEONE MET CAN BE ARCHIVED IS WRONG; '; end if;
  insert into public.properties (address) values ('9 Rbchip Street, Rbvale') returning id into fpid;
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rbten', 'property_id', fpid)); c3 := (r->>'contact_id')::uuid;
  if coalesce(((r->>'file')::boolean and (select not profile_only from public.properties where id = fpid) and not exists (select 1 from public.property_people where property_id = fpid)), false) then out := out || 'met at a property file: the file is left as it is; '; good := good + 1; else bad := bad + 1; out := out || 'MET AT A PROPERTY FILE: THE FILE IS LEFT AS IT IS IS WRONG; '; end if;
  perform public.agent_person_archive(c3);
  if coalesce(((select archived_at is not null from public.crm_contacts where id = c3)), false) then out := out || 'living at a file''s address doesn''t stop archiving; '; good := good + 1; else bad := bad + 1; out := out || 'LIVING AT A FILE''S ADDRESS DOESN''T STOP ARCHIVING IS WRONG; '; end if;

  perform set_config('request.jwt.claims', '', true);
  if coalesce((md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = '760e3d102c39745128881f89f0bf8534'), false) then out := out || 'the signing guard unchanged; '; good := good + 1; else bad := bad + 1; out := out || 'THE SIGNING GUARD UNCHANGED IS WRONG; '; end if;
  raise exception 'ROLLBACK %', case when bad = 0 then 'all ' || good || ' checks passed' else 'PROBLEMS: ' || bad || ' of ' || (good + bad) end || E'\n' || out;
end $t$;
