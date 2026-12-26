set local statement_timeout = '20s';
-- Rollback test for migration 101 (Contact chips, and "Edit these chips"). Run with onboarding/tests/contact-chips-rollback.js, which puts
-- the whole migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept.
-- Lower case reads as expected; CAPITALS mean something was wrong; the first line counts them. Needs Pipeline views' migration first (on
-- the local stand-in: tests/leads-cards-build.sh, then 099). Written to run as the practice run on LIVE (once Tim says "ready", by the thread)
-- as well as locally: it only reads what is already there and writes invented rows of its own (names Rbsomething, addresses "n Rbchip
-- Street, Rbvale", numbers 021 000 07xx), all undone by the final raise. Nothing is sent. It prints labels only, never a real row.
do $t$
declare out text := ''; good int := 0; bad int := 0; j jsonb; j2 jsonb; r jsonb; r2 jsonb; n int; n2 int; x text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-chip-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  mine text[] := array['agent_tap_extra', 'agent_person_link_resolve', 'agent_people_cards', 'agent_people', 'agent_person_archive', 'lead_doubts_json', 'agent_tap_hide', 'agent_tap_rename', 'agent_met_save', 'agent_met_add',
    'agent_met_tidy', 'agent_met_tidied', 'agent_met_doubts', 'agent_met_about', 'met_no', 'met_name_here', 'person_join_take', 'met_person_join', 'met_carry', 'met_consent', 'met_answer', 'met_lives_end', 'met_file_ended', 'met_owned_at', 'met_ended_at', 'met_known', 'lead_tile_json', 'lead_possible_same'];
  fns_before text; trg_before text; pol_before text; acl_before text; comm_before text; tap_before text; con_before text; link_before text;
  pat uuid; pat2 uuid; jo uuid; own uuid; ll uuid; nb uuid; sam uuid; a1 uuid; a2 uuid; a3 uuid; c1 uuid; c2 uuid; c3 uuid; t1 uuid; t2 uuid; lk uuid; pid uuid; fpid uuid; lid uuid; tl int; pr_n int; ld_n int; today date := (now() at time zone 'Pacific/Auckland')::date;
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then raise exception 'STOPPED: the signing guard is not the one expected, so nothing was run'; end if;
  if to_regprocedure('public.agent_met_save(jsonb)') is not null then raise exception 'STOPPED: 101 is already applied here'; end if;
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
  for r in select * from (values ('agent_tap_extra', 'ef016201de2ecf974e3e1b3e3795e410'), ('agent_person_link_resolve', '216f36692096c162cb2ba66af9f94c81'),
      ('agent_people_cards', '97fa60788cc9cbf2b260dd68ecaba519'), ('agent_people', 'fb01deb5cd01d8d5a59876ede8a9a8ec'), ('agent_person_archive', '92547bbba0fd504254236d843663a942'),
      ('lead_doubts_json', '429da250d8880c782112e8830530c773'), ('person_join_take', 'fe59af0a636379f81d952a000fa394bd'),
      ('lead_tile_json', 'c10e752a4ee1665b6c02582c64432828'), ('lead_possible_same', '9e37938ed264efc077f4cf65725431e7')) v(fn, was) loop
    if (select md5(p.prosrc) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = r.fn) is distinct from r.was then
      raise exception 'STOPPED: % is not the function 101 was written from. Read it again and put 101''s marked lines into it', r.fn;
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
    on conflict (list, lower(trim(item))) do update set archived_at = null, hidden = false returning * into r;   -- 101: and shown again if it was hidden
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
alter table public.crm_communications add column client_key text, add column met jsonb, add column met_said jsonb, add column met_tidied_at timestamptz;
alter table public.crm_communications add constraint crm_communications_client_key_check check (client_key is null or client_key ~ '^[A-Za-z0-9_-]{8,64}$');
alter table public.crm_communications add constraint crm_communications_met_check check ((met is null or jsonb_typeof(met) = 'object') and (met_said is null or jsonb_typeof(met_said) = 'object'));
create unique index crm_communications_client_key on public.crm_communications (client_key) where client_key is not null;
create index crm_communications_met on public.crm_communications (occurred_at desc) where met is not null;

alter table public.person_links drop constraint person_links_source_check;
alter table public.person_links add constraint person_links_source_check
  check (source in ('property_people', 'agreement_people', 'prelisting', 'offer_signer', 'lawyer_link', 'ql_listing', 'ql_seller_lead', 'lead', 'lead_person', 'named_share', 'met'));

create function public.met_no(p_contact uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.crm_contacts c where c.id = p_contact and (c.marketing_consent = 'opted_out' or c.status = 'do_not_contact'
    or exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.opted_out_at is not null)));
$$;

create function public.met_lives_end(p_contact uuid) returns void
language sql security definer set search_path = public as $$
  update public.crm_property_links o set is_current = false, ended_on = coalesce(o.ended_on, (now() at time zone 'Pacific/Auckland')::date)
   where o.contact_id = p_contact and o.role = 'occupier' and o.source = 'met' and o.is_current
     and exists (select 1 from public.crm_property_links w where w.contact_id = o.contact_id and w.property_id = o.property_id and w.role = 'owner' and w.is_current);
$$;

create function public.met_file_ended(p_contact uuid, p_property uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.crm_property_links x where x.contact_id = p_contact and x.property_id = p_property and x.role = 'owner' and not x.is_current
    and (x.source in ('property_people', 'agreement_people', 'prelisting', 'offer_signer', 'lawyer_link', 'ql_listing', 'ql_seller_lead')
      or exists (select 1 from public.person_links f join public.property_people pp on pp.id = f.source_id where f.source = 'property_people' and f.contact_id = x.contact_id and pp.property_id = x.property_id and pp.role = 'former')));
$$;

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

create function public.met_ended_at(p_link uuid) returns timestamptz
language sql stable security definer set search_path = public as $$
  select greatest(coalesce((select case when h.after->>'is_current' = 'false' and k.source is distinct from 'lead' then h.at end from public.crm_contact_changes h
      where h.contact_id = k.contact_id and h.target = k.id and h.what in ('owns_add', 'owns_remove') order by h.at desc limit 1), k.updated_at), k.ended_on::timestamp at time zone 'Pacific/Auckland')
    from public.crm_property_links k where k.id = p_link and not k.is_current;
$$;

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

create or replace function public.person_join_take(p_link uuid) returns void language plpgsql set search_path = public as $$
declare l public.person_links; who uuid[]; them uuid[]; pps uuid[]; pls uuid[]; pid uuid; nm text;
begin
  for i in 1 .. 8 loop
    begin
      select * into l from public.person_links where id = p_link for update nowait;
      if l.id is null or l.doubt is null or l.doubt_contact_id is null then return; end if;   -- nothing to join: agent_person_link_resolve says why
      who := array[l.contact_id, l.doubt_contact_id]; them := '{}'; pid := null; nm := null;
      perform 1 from public.crm_contacts where id = any (who) for update nowait;
      perform 1 from public.person_links where contact_id = any (who) or (doubt_contact_id = l.contact_id and doubt is not null) for update nowait;
      perform 1 from public.crm_contact_methods where contact_id = any (who) for update nowait;
      perform 1 from public.crm_property_links where contact_id = any (who) for no key update nowait;
      perform 1 from public.crm_profiles where contact_id = any (who) for no key update nowait;
      perform 1 from public.qa_answers where contact_id = any (who) for no key update nowait;
      perform 1 from public.properties where id = l.property_id or id in (select x.property_id from public.crm_property_links x where x.contact_id = l.contact_id) for key share nowait;
      perform 1 from public.property_documents d where d.id = (select c.card_doc_id from public.crm_contacts c where c.id = l.contact_id) for key share nowait;
      pps := array(select x.source_id from public.person_links x where x.contact_id = l.contact_id and x.source = 'property_people');
      pls := array(select x.source_id from public.person_links x where x.contact_id = l.contact_id and x.source = 'prelisting');
      perform 1 from public.prelistings where id = any (pls) for no key update nowait;
      perform 1 from public.properties where id in (select pl.property_id from public.prelistings pl where pl.id = any (pls)) for no key update nowait;
      if l.source = 'agreement_people' then
        perform 1 from public.agreement_people where id = l.source_id for no key update nowait;
        select a.property_id, y.legal_name into pid, nm from public.agreement_people y join public.agreements a on a.id = y.agreement_id where y.id = l.source_id;
        pps := pps || array(select x.id from public.property_people x where x.property_id = pid);
        perform 1 from public.property_timelines where property_id = pid and closed_at is null for no key update nowait;   -- 098's campaign_person_off notes there when that save gives a row on the file another name
      elsif l.source = 'ql_listing' then perform 1 from public.ql_listings where id = l.source_id for no key update nowait;
      elsif l.source in ('lead', 'lead_person') then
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
        perform 1 from public.crm_contacts where id in (select x.contact_id from public.leads x where x.contact_id is not null and x.id in (select y.lead_id from public.lead_people y where y.contact_id = l.contact_id)) for update nowait;
      end if;   -- 101
      perform 1 from public.property_people where id = any (pps) for no key update nowait;
      perform 1 from public.person_links where source = 'property_people' and source_id = any (pps) for update nowait;
      if l.source in ('agreement_people', 'lead', 'lead_person') then
        if l.source = 'agreement_people' then them := array(select x.contact_id from public.person_links x where x.source = 'property_people' and x.source_id = any (pps) union select x.contact_id from public.property_people x where x.id = any (pps) and x.contact_id is not null);
        else them := array(select x.contact_id from public.leads x where x.contact_id is not null and x.id = case when l.source = 'lead' then l.source_id else (select y.lead_id from public.lead_people y where y.id = l.source_id) end); end if;
        perform 1 from public.crm_contacts where id = any (them) for update nowait;
        perform 1 from public.crm_property_links where contact_id = any (them) for no key update nowait;
      end if;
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
  select * into fl from public.person_links x where x.id = p_file and x.role = 'owner';
  own := array(select x from public.crm_property_links x where x.contact_id = p_dup and x.role = 'owner' and x.is_current order by x.created_at, x.id);
  shut := array(select x from public.crm_property_links x where x.contact_id = p_target and x.role = 'owner' and not x.is_current
    and exists (select 1 from unnest(own) y where y.property_id = x.property_id and not coalesce(y.source, '') = any (files)) and x.property_id is distinct from fl.property_id
    and (public.met_file_ended(p_target, x.property_id) or not coalesce(public.met_owned_at(p_dup, x.property_id) > public.met_ended_at(x.id), false)));
  byfile := array(select y.property_id from unnest(shut) y where public.met_file_ended(p_target, y.property_id));
  select c.marketing_consent = 'opted_in' into yes from public.crm_contacts c where c.id = p_target;
  if cardinality(shut) > 0 then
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
      ob := public.contact_own_state(k.id);
      update public.crm_property_links set is_current = true, ended_on = null, notes = coalesce(notes, h.notes), source = case when source = 'lead' and h.source = 'relab_tim' then h.source else source end where id = k.id;
      if not (coalesce(k.source, '') = any (files) or coalesce(h.source, '') = any (files) or h.property_id is not distinct from fl.property_id) then
        perform public.contact_change_put(p_target, 'owns_add', k.id, 'What they own changed: ' || public.contact_lbl((select p.address from public.properties p where p.id = h.property_id)), ob, public.contact_own_state(k.id),
          jsonb_build_array(jsonb_build_object('table', 'crm_contacts', 'id', p_dup)));
      end if;
    end if;
  end loop;
  perform public.met_lives_end(p_target);   -- living there on one record, owning it on the other: the owner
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

create function public.met_known(p_contact uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_build_object('how', c.how_met, 'met_on', c.met_on,
      'place', coalesce((select p.address from public.crm_property_links x join public.properties p on p.id = x.property_id where x.contact_id = c.id and x.is_current and x.role in ('owner', 'occupier') and p.address <> '' and not public.property_is_removed(p.id) order by x.created_at desc limit 1),
        (select m.met->>'place' from public.crm_communication_links x join public.crm_communications m on m.id = x.communication_id where x.contact_id = c.id and m.met->>'place' <> '' order by m.occurred_at desc limit 1)),
      'number', (select m.value from public.crm_contact_methods m where m.contact_id = c.id order by (m.kind in ('mobile', 'phone')) desc, m.is_primary desc, m.created_at limit 1))
    from public.crm_contacts c where c.id = p_contact and coalesce(nullif(btrim(c.display_name), ''), nullif(btrim(c.legal_name), ''), nullif(btrim(c.preferred_name), '')) is null), '{}'::jsonb);
$$;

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

  fshut := owns and not might and pid is not null and public.met_file_ended(cid, pid);
  shut := fshut or (owns and not might and pid is not null and exists (select 1 from public.crm_property_links z where z.contact_id = cid and z.property_id = pid and z.role = 'owner' and not z.is_current and not coalesce(ts > public.met_ended_at(z.id), false)));
  pot := owns and not might and (pid is not null or pl <> '') and not shut;
  if pid is not null and not might then
    select * into ex from public.crm_property_links z where z.contact_id = cid and z.property_id = pid and z.role = 'owner';
    if owns then
      if (ex.id is null or not ex.is_current) and not shut then
        ob := case when ex.id is null then '{}'::jsonb else public.contact_own_state(ex.id) end;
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

  select * into c from public.crm_contacts where id = cid;
  if c.how_met is null or (isnew and c.met_on is null and c.how_met_note is null) then
    perform public.agent_contact_save(cid, jsonb_build_object('how_met', jsonb_build_object('how', hk, 'on', d::text, 'note', hn)));
  end if;

  perform public.agent_person_tag(cid, btrim(left(who, 40)), true);
  foreach t in array sit loop perform public.agent_person_tag(cid, btrim(left(t, 40)), true); end loop;
  if pot then perform public.agent_person_tag(cid, 'Potential seller', true); end if;
  if exists (select 1 from unnest(sit) z where lower(z) = 'happy to get updates') then cons := public.met_consent(cid, dc, how, d); end if;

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
  select * into m from public.crm_communications where id = p_touch and met is not null;
  if m.id is null then raise exception 'Not found'; end if;
  update public.crm_communications c set met_tidied_at = case when coalesce(p_on, true) then now() end
   where c.met is not null and (c.id = m.id or exists (select 1 from public.crm_communication_links x join public.crm_communication_links y on y.contact_id = x.contact_id where x.communication_id = m.id and y.communication_id = c.id))
     and case when coalesce(p_on, true) then c.met_tidied_at is null else c.id = m.id or c.met_tidied_at = m.met_tidied_at end;
  select * into m from public.crm_communications where id = p_touch;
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
   where x.source = 'met' and x.doubt is not null and o.archived_at is null and (p_contact is null or p_contact in (x.contact_id, x.doubt_contact_id)));
end $$;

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

revoke all on function public.agent_tap_hide(text, text, boolean), public.agent_tap_rename(text, text, text), public.agent_met_save(jsonb), public.agent_met_add(uuid, jsonb), public.agent_met_tidy(),
  public.agent_met_tidied(uuid, boolean), public.agent_met_doubts(uuid), public.agent_met_about(uuid) from public, anon;
grant execute on function public.agent_tap_hide(text, text, boolean), public.agent_tap_rename(text, text, text), public.agent_met_save(jsonb), public.agent_met_add(uuid, jsonb), public.agent_met_tidy(),
  public.agent_met_tidied(uuid, boolean), public.agent_met_doubts(uuid), public.agent_met_about(uuid) to authenticated;
revoke all on function public.met_no(uuid), public.met_known(uuid), public.met_name_here(text, uuid, text), public.met_carry(uuid, uuid), public.met_person_join(uuid, uuid, uuid), public.met_file_ended(uuid, uuid), public.met_owned_at(uuid, uuid), public.met_ended_at(uuid), public.met_consent(uuid, uuid, text, date), public.met_answer(uuid), public.met_lives_end(uuid) from public, anon, authenticated;$mig$;

  -- ── applying it changes nothing stored, and no other function, trigger or policy ──
  if coalesce(((select md5(coalesce(string_agg((to_jsonb(q) - 'client_key' - 'met' - 'met_said' - 'met_tidied_at')::text, '|' order by q.id), '')) from public.crm_communications q) = comm_before), false) then out := out || 'no touch changed; '; good := good + 1; else bad := bad + 1; out := out || 'NO TOUCH CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg((to_jsonb(q) - 'hidden')::text, '|' order by q.id), '')) from public.tap_list_extras q) = tap_before and not exists (select 1 from public.tap_list_extras where hidden)), false) then out := out || 'no chip changed, none hidden; '; good := good + 1; else bad := bad + 1; out := out || 'NO CHIP CHANGED, NONE HIDDEN IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.crm_contacts q) = con_before), false) then out := out || 'no person changed; '; good := good + 1; else bad := bad + 1; out := out || 'NO PERSON CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.person_links q) = link_before), false) then out := out || 'no person link changed; '; good := good + 1; else bad := bad + 1; out := out || 'NO PERSON LINK CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(string_agg(p.proname || md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (mine)) = fns_before), false) then out := out || 'no other function changed; '; good := good + 1; else bad := bad + 1; out := out || 'NO OTHER FUNCTION CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) from pg_trigger where not tgisinternal) = trg_before), false) then out := out || 'no trigger changed; '; good := good + 1; else bad := bad + 1; out := out || 'NO TRIGGER CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q) = pol_before), false) then out := out || 'no policy changed; '; good := good + 1; else bad := bad + 1; out := out || 'NO POLICY CHANGED IS WRONG; '; end if;
  if coalesce(((select string_agg(p.proname || coalesce(p.proacl::text, ''), ',' order by p.proname) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('agent_tap_extra', 'agent_person_link_resolve', 'agent_people_cards', 'person_join_take', 'agent_people', 'agent_person_archive', 'lead_doubts_json', 'lead_tile_json', 'lead_possible_same')) = acl_before), false) then out := out || 'those replaced keep their grants; '; good := good + 1; else bad := bad + 1; out := out || 'THOSE REPLACED KEEP THEIR GRANTS IS WRONG; '; end if;
  if coalesce(((select bool_and((p.prosecdef or p.proname in ('person_join_take', 'lead_tile_json')) and p.proconfig @> array['search_path=public'] and not has_function_privilege('anon', p.oid, 'execute') and has_function_privilege('authenticated', p.oid, 'execute') = (p.proname like 'agent%')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (mine))), false) then out := out || 'every function definer, search path set, closed to anon, helpers closed to all; '; good := good + 1; else bad := bad + 1; out := out || 'EVERY FUNCTION DEFINER, SEARCH PATH SET, CLOSED TO ANON, HELPERS CLOSED TO ALL IS WRONG; '; end if;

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
  r := public.agent_met_save(jsonb_build_object('how', 'Phone call', 'who', 'Just met', 'name', 'rbpat', 'phone', '+64 21 000 0701', 'address', '14 Rbchip Street, Rbvale'));
  if coalesce((r->>'contact_id' = pat::text and not (r->>'new_person')::boolean and r->>'onto' = 'Rbpat' and (select count(*) = 1 from public.crm_contact_methods where contact_id = pat)), false) then out := out || 'met again at the same address with their own number: the same person; '; good := good + 1; else bad := bad + 1; out := out || 'MET AGAIN AT THE SAME ADDRESS WITH THEIR OWN NUMBER: THE SAME PERSON IS WRONG; '; end if;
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
  perform public.lead_method(jo, 'phone', '021 000 0704', null, 'given', null, null); perform public.agent_contact_save(jo, '{"consent":{"state":"opted_out","how":"Rb asked to stop"}}');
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

  -- ══ review 1 (25 December 2026): first names only, as he types them at a door ══
  -- ── R1. saved with no name: People knows them by their address, their number or how they met ──
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","sit":["Call back"],"address":"30 Rbchip Street, Rbvale","phone":"021 000 0730"}'); a1 := (r->>'contact_id')::uuid;
  select q into j from jsonb_array_elements(public.agent_people()) q where q->>'id' = a1::text;
  if coalesce((j->>'name' = '' and j->>'place' = '30 Rbchip Street, Rbvale' and j->>'number' = '021 000 0730' and j->>'how' = 'door_knocking' and j->>'met_on' = today::text), false) then out := out || 'r1 no name: on people with the address, the number and how they met; '; good := good + 1; else bad := bad + 1; out := out || 'R1 NO NAME: ON PEOPLE WITH THE ADDRESS, THE NUMBER AND HOW THEY MET IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Event","who":"Just met","note":"Rb red hat"}');
  select q into j from jsonb_array_elements(public.agent_people()) q where q->>'id' = r->>'contact_id';
  if coalesce((j ? 'place' and j->>'place' is null and j->>'number' is null and j->>'how' = 'event'), false) then out := out || 'r1 no name, address or number: how they met; '; good := good + 1; else bad := bad + 1; out := out || 'R1 NO NAME, ADDRESS OR NUMBER: HOW THEY MET IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Event","who":"Just met","place":"Rbvale"}');
  if coalesce(((select q->>'place' = 'Rbvale' from jsonb_array_elements(public.agent_people()) q where q->>'id' = r->>'contact_id')), false) then out := out || 'r1 only a suburb: the suburb; '; good := good + 1; else bad := bad + 1; out := out || 'R1 ONLY A SUBURB: THE SUBURB IS WRONG; '; end if;
  if coalesce(((select not (q ? 'place') and not (q ? 'number') from jsonb_array_elements(public.agent_people()) q where q->>'id' = pat::text)), false) then out := out || 'r1 anyone with a name is listed as before; '; good := good + 1; else bad := bad + 1; out := out || 'R1 ANYONE WITH A NAME IS LISTED AS BEFORE IS WRONG; '; end if;

  -- ── R2. a first name already at that address, with a number that is not theirs ──
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvsam","phone":"021 000 0731","address":"31 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid;
  if coalesce(((r->>'new_person')::boolean and r->>'onto' is null), false) then out := out || 'r2 the first rvsam is new; '; good := good + 1; else bad := bad + 1; out := out || 'R2 THE FIRST RVSAM IS NEW IS WRONG; '; end if;
  r := public.agent_met_save('{"client_key":"rb-r2-key-0001","how":"Door knock","who":"Buyer","name":"Rvsam","phone":"027 000 0732","address":"31 Rbchip Street, Rbvale"}'); a2 := (r->>'contact_id')::uuid;
  if coalesce((a2 <> a1 and (r->>'new_person')::boolean and r->>'doubt_contact' = a1::text and r->>'doubt' like 'Same name at the same address as Rvsam%this number is not one of theirs%'), false) then out := out || 'r2 another number: a new person, and a question; '; good := good + 1; else bad := bad + 1; out := out || 'R2 ANOTHER NUMBER: A NEW PERSON, AND A QUESTION IS WRONG; '; end if;
  if coalesce(((select count(*) = 1 and min(value) = '021 000 0731' from public.crm_contact_methods where contact_id = a1) and exists (select 1 from jsonb_array_elements(public.agent_met_doubts()) q where q->>'contact_id' = a2::text and q->>'other_id' = a1::text)), false) then out := out || 'r2 the record he had is untouched, and home asks; '; good := good + 1; else bad := bad + 1; out := out || 'R2 THE RECORD HE HAD IS UNTOUCHED, AND HOME ASKS IS WRONG; '; end if;
  r := public.agent_met_save('{"client_key":"rb-r2-key-0002","how":"Phone call","who":"Neighbour","name":"rvsam","phone":"+64 27 000 0732","address":"31 Rbchip Street, Rbvale"}');
  if coalesce((r->>'contact_id' = a2::text and not (r->>'new_person')::boolean and r->>'onto' = 'Rvsam'), false) then out := out || 'r2 the number says which of the two, and the answer names the record; '; good := good + 1; else bad := bad + 1; out := out || 'R2 THE NUMBER SAYS WHICH OF THE TWO, AND THE ANSWER NAMES THE RECORD IS WRONG; '; end if;
  r := public.agent_met_save('{"client_key":"rb-r2-key-0002"}');
  if coalesce(((r->>'already_saved')::boolean and r->>'onto' = 'Rvsam' and not (r->>'new_person')::boolean), false) then out := out || 'r2 sent again: the same things said; '; good := good + 1; else bad := bad + 1; out := out || 'R2 SENT AGAIN: THE SAME THINGS SAID IS WRONG; '; end if;
  -- one who had no number at all: his typed number is not one of theirs either
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvlou","address":"32 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvlou","address":"32 Rbchip Street, Rbvale"}');
  if coalesce((r->>'contact_id' = a1::text and r->>'onto' = 'Rvlou'), false) then out := out || 'r2 no number typed: the same person, by name; '; good := good + 1; else bad := bad + 1; out := out || 'R2 NO NUMBER TYPED: THE SAME PERSON, BY NAME IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvlou","phone":"021 000 0733","address":"32 Rbchip Street, Rbvale"}');
  if coalesce((r->>'contact_id' <> a1::text and r->>'doubt_contact' = a1::text), false) then out := out || 'r2 they had no number: asked, not joined; '; good := good + 1; else bad := bad + 1; out := out || 'R2 THEY HAD NO NUMBER: ASKED, NOT JOINED IS WRONG; '; end if;
  -- the same for Might sell, by agent_met_save's own rule; quick capture itself stays as it is
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Rvsam","phone":"022 000 0734","address":"31 Rbchip Street, Rbvale"}'); a3 := (r->>'contact_id')::uuid;
  if coalesce((a3 not in (a1, a2) and (r->>'new_person')::boolean and r->>'doubt' like 'Same name at the same address as Rvsam%' and (select contact_id = a3 and doubt is not null and role = 'owner' from public.person_links where source = 'lead' and source_id = (r->>'lead_id')::uuid)
    and (select display_name = 'Rvsam' and relationship = 'lead' from public.crm_contacts where id = a3) and (select count(*) = 1 and min(value) = '022 000 0734' from public.crm_contact_methods where contact_id = a3)), false) then out := out || 'r2 might sell: a new person on the lead, with the question on the lead; '; good := good + 1; else bad := bad + 1; out := out || 'R2 MIGHT SELL: A NEW PERSON ON THE LEAD, WITH THE QUESTION ON THE LEAD IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Phone call","who":"Might sell","name":"Rvsam","phone":"027 000 0732","address":"31 Rbchip Street, Rbvale"}');
  if coalesce((r->>'contact_id' = a2::text and r->>'onto' = 'Rvsam' and (select contact_id = a2 from public.leads where id = (r->>'lead_id')::uuid)), false) then out := out || 'r2 might sell with their own number: on their record; '; good := good + 1; else bad := bad + 1; out := out || 'R2 MIGHT SELL WITH THEIR OWN NUMBER: ON THEIR RECORD IS WRONG; '; end if;
  j := public.agent_lead_create('{"kind":"seller","address":"32 Rbchip Street, Rbvale","name":"Rvlou","phone":"021 000 0735"}');
  if coalesce((j->'person'->>'matched_by' = 'name'), false) then out := out || 'r2 quick capture joins by name as it always has; '; good := good + 1; else bad := bad + 1; out := out || 'R2 QUICK CAPTURE JOINS BY NAME AS IT ALWAYS HAS IS WRONG; '; end if;

  -- ── R3. same person: all of them, or nothing ──
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvlead","phone":"021 000 0736"}'); a1 := (r->>'contact_id')::uuid;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvlead","phone":"021 000 0736"}'); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  j := public.agent_lead_create(jsonb_build_object('kind', 'seller', 'contact_id', a2, 'place', 'Rbvale one')); j2 := public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'contact_id', a2, 'place', 'Rbvale two'));
  perform public.agent_contact_save(a1, '{"consent":{"state":"opted_in","how":"Rb asked"}}'); perform public.agent_contact_save(a2, '{"consent":{"state":"opted_out","how":"Rb asked to stop"},"notes":"Rb said once"}');
  perform public.agent_person_link_resolve(lk, true);
  if coalesce(((select archived_at is not null and custom->>'joined_to' = a1::text from public.crm_contacts where id = a2) and not exists (select 1 from public.person_links where contact_id = a2) and not exists (select 1 from public.lead_people where contact_id = a2)), false) then out := out || 'r3 joined after two leads were started: one person; '; good := good + 1; else bad := bad + 1; out := out || 'R3 JOINED AFTER TWO LEADS WERE STARTED: ONE PERSON IS WRONG; '; end if;
  if coalesce(((select count(*) = 2 from public.leads where id in ((j->>'id')::uuid, (j2->>'id')::uuid) and contact_id = a1) and (select count(*) = 2 from public.lead_people where contact_id = a1)), false) then out := out || 'r3 both leads went across; '; good := good + 1; else bad := bad + 1; out := out || 'R3 BOTH LEADS WENT ACROSS IS WRONG; '; end if;
  if coalesce(((select marketing_consent = 'opted_out' and (length(notes) - length(replace(notes, 'Rb said once', ''))) = length('Rb said once') from public.crm_contacts where id = a1)), false) then out := out || 'r3 their no went across, over a yes, and their notes once; '; good := good + 1; else bad := bad + 1; out := out || 'R3 THEIR NO WENT ACROSS, OVER A YES, AND THEIR NOTES ONCE IS WRONG; '; end if;
  -- another meeting's question about somebody else, and a way to reach them ticked opted out, and do not contact
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvkit","phone":"021 000 0737"}'); a1 := (r->>'contact_id')::uuid;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvnel","phone":"021 000 0738"}'); a3 := (r->>'contact_id')::uuid;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvkit","phone":"021 000 0737","address":"33 Rbchip Street, Rbvale"}'); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvkit","address":"33 Rbchip Street, Rbvale"}');
  update public.person_links set doubt = 'Rb same number', doubt_contact_id = a3 where source = 'met' and source_id = (r->>'id')::uuid;
  update public.crm_contact_methods set opted_out_at = now() where contact_id = a2; update public.crm_contacts set status = 'do_not_contact' where id = a2;
  perform public.agent_person_link_resolve(lk, true);
  if coalesce(((select archived_at is not null from public.crm_contacts where id = a2) and (select contact_id = a1 and doubt_contact_id = a3 and doubt is not null from public.person_links where source = 'met' and source_id = (r->>'id')::uuid)), false) then out := out || 'r3 a question about somebody else goes with them, and still waits; '; good := good + 1; else bad := bad + 1; out := out || 'R3 A QUESTION ABOUT SOMEBODY ELSE GOES WITH THEM, AND STILL WAITS IS WRONG; '; end if;
  if coalesce(((select status = 'do_not_contact' from public.crm_contacts where id = a1) and (select count(*) = 1 and bool_and(opted_out_at is not null) from public.crm_contact_methods where contact_id = a1)), false) then out := out || 'r3 a number opted out and do not contact go across; '; good := good + 1; else bad := bad + 1; out := out || 'R3 A NUMBER OPTED OUT AND DO NOT CONTACT GO ACROSS IS WRONG; '; end if;
  -- something that has to stay on the newer record: nothing changes, and it says why
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvfil","phone":"021 000 0739"}'); a1 := (r->>'contact_id')::uuid;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvfil","phone":"021 000 0739"}'); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  j := public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'contact_id', a2, 'place', 'Rbvale three'));
  insert into public.person_links (contact_id, source, source_id, property_id, role, matched_by) values (a2, 'property_people', gen_random_uuid(), fpid, 'owner', 'new');
  begin perform public.agent_person_link_resolve(lk, true); bad := bad + 1; out := out || 'R3 THE NEWER RECORD ON A PROPERTY FILE WAS ALLOWED; '; exception when others then if position('on a property file, so the two can''t be joined' in sqlerrm) > 0 then out := out || 'r3 the newer record on a property file: refused; '; good := good + 1; else bad := bad + 1; out := out || 'R3 THE NEWER RECORD ON A PROPERTY FILE FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  if coalesce(((select doubt is not null and contact_id = a2 and doubt_contact_id = a1 from public.person_links where id = lk) and (select contact_id = a2 from public.leads where id = (j->>'id')::uuid) and (select archived_at is null from public.crm_contacts where id = a2)
    and (select count(*) = 1 from public.crm_contact_methods where contact_id = a1)), false) then out := out || 'r3 nothing moved, and the question stays; '; good := good + 1; else bad := bad + 1; out := out || 'R3 NOTHING MOVED, AND THE QUESTION STAYS IS WRONG; '; end if;
  -- a Might sell's own question, with a second meeting on the new record: finished too
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvmia","phone":"021 000 0740"}'); a1 := (r->>'contact_id')::uuid;
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Rvmia","phone":"021 000 0740","address":"34 Rbchip Street, Rbvale"}'); a2 := (r->>'contact_id')::uuid;
  perform public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvmia","address":"34 Rbchip Street, Rbvale"}');
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'lead_id')::uuid; perform public.agent_person_link_resolve(lk, true);
  if coalesce((a1 <> a2 and (select archived_at is not null from public.crm_contacts where id = a2) and (select contact_id = a1 from public.leads where id = (r->>'lead_id')::uuid) and (select count(*) = 3 from public.crm_communication_links where contact_id = a1)), false) then out := out || 'r3 a might sell question with another meeting: one person; '; good := good + 1; else bad := bad + 1; out := out || 'R3 A MIGHT SELL QUESTION WITH ANOTHER MEETING: ONE PERSON IS WRONG; '; end if;
  -- quick capture's own question, with no meeting anywhere: exactly as today (their other lead stays, and so does its yes or no)
  j := public.agent_lead_create('{"kind":"seller","place":"Rbvale","name":"Rvold","phone":"021 000 0741"}'); a1 := (j->'person'->>'contact_id')::uuid;
  j := public.agent_lead_create('{"kind":"seller","place":"Rbvale","name":"Rvold","phone":"021 000 0741"}'); a2 := (j->'person'->>'contact_id')::uuid;
  perform public.agent_contact_save(a2, '{"how_met":{"how":"letter"},"consent":{"state":"opted_in","how":"Rb"}}');
  j2 := public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'contact_id', a2, 'place', 'Rbvale'));
  perform public.agent_person_link_resolve((select id from public.person_links where source = 'lead' and source_id = (j->>'id')::uuid), true);
  if coalesce(((select archived_at is null from public.crm_contacts where id = a2) and (select contact_id = a2 from public.leads where id = (j2->>'id')::uuid)), false) then out := out || 'r3 quick capture''s own question: as today; '; good := good + 1; else bad := bad + 1; out := out || 'R3 QUICK CAPTURE''S OWN QUESTION: AS TODAY IS WRONG; '; end if;
  j := public.agent_lead_create('{"kind":"seller","place":"Rbvale","name":"Rvone","phone":"021 000 0742"}'); a1 := (j->'person'->>'contact_id')::uuid;
  j := public.agent_lead_create('{"kind":"seller","place":"Rbvale","name":"Rvone","phone":"021 000 0742"}'); a2 := (j->'person'->>'contact_id')::uuid;
  perform public.agent_contact_save(a2, '{"how_met":{"how":"letter"},"consent":{"state":"opted_in","how":"Rb"}}');
  perform public.agent_person_link_resolve((select id from public.person_links where source = 'lead' and source_id = (j->>'id')::uuid), true);
  if coalesce(((select archived_at is not null from public.crm_contacts where id = a2) and (select how_met is null and marketing_consent = 'unknown' from public.crm_contacts where id = a1)), false) then out := out || 'r3 and nothing more is carried across there than today; '; good := good + 1; else bad := bad + 1; out := out || 'R3 AND NOTHING MORE IS CARRIED ACROSS THERE THAN TODAY IS WRONG; '; end if;

  insert into public.crm_contacts (kind, display_name, lead_source, notes) values ('person', 'Rvnul', 'lead', 'Rb nul') returning id into a1; insert into public.crm_contacts (kind, display_name, lead_source) values ('person', 'Rvnul', 'lead') returning id into a2;
  perform public.lead_person_join(null, a1, a2);
  if coalesce(((select notes is null from public.crm_contacts where id = a2) and (select not (custom ? 'joined_to') from public.crm_contacts where id = a1)), false) then out := out || 'r3 a join with no lead does nothing for anyone but a meeting, as today; '; good := good + 1; else bad := bad + 1; out := out || 'R3 A JOIN WITH NO LEAD DOES NOTHING FOR ANYONE BUT A MEETING, AS TODAY IS WRONG; '; end if;

  -- ── R4. someone archived is not asked about, and nothing is joined onto them ──
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvarc","phone":"021 000 0743"}'); a1 := (r->>'contact_id')::uuid;
  r := public.agent_met_save('{"client_key":"rb-r4-key-0001","how":"Event","who":"Just met","name":"Rvarc","phone":"021 000 0743"}'); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid; perform public.agent_person_archive(a1);
  if coalesce((jsonb_array_length(public.agent_met_doubts(a2)) = 0 and jsonb_array_length(public.agent_met_about(a2)->'doubts') = 0 and not exists (select 1 from jsonb_array_elements(public.agent_met_doubts()) q where q->>'link_id' = lk::text)
    and public.agent_met_save('{"client_key":"rb-r4-key-0001"}')->>'doubt' is null), false) then out := out || 'r4 the other one archived: not asked; '; good := good + 1; else bad := bad + 1; out := out || 'R4 THE OTHER ONE ARCHIVED: NOT ASKED IS WRONG; '; end if;
  begin perform public.agent_person_link_resolve(lk, true); bad := bad + 1; out := out || 'R4 JOINING ONTO AN ARCHIVED RECORD WAS ALLOWED; '; exception when others then if position('is archived, so the two can''t be joined' in sqlerrm) > 0 then out := out || 'r4 joining onto an archived record: refused; '; good := good + 1; else bad := bad + 1; out := out || 'R4 JOINING ONTO AN ARCHIVED RECORD FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  if coalesce(((select archived_at is null from public.crm_contacts where id = a2) and (select doubt is not null and contact_id = a2 from public.person_links where id = lk)), false) then out := out || 'r4 and nothing changed; '; good := good + 1; else bad := bad + 1; out := out || 'R4 AND NOTHING CHANGED IS WRONG; '; end if;
  perform public.agent_person_restore(a1);
  if coalesce((jsonb_array_length(public.agent_met_doubts(a2)) = 1), false) then out := out || 'r4 brought back: asked again; '; good := good + 1; else bad := bad + 1; out := out || 'R4 BROUGHT BACK: ASKED AGAIN IS WRONG; '; end if;
  perform public.agent_person_archive(a2);
  if coalesce((jsonb_array_length(public.agent_met_doubts(a1)) = 0), false) then out := out || 'r4 the newer one archived: not asked; '; good := good + 1; else bad := bad + 1; out := out || 'R4 THE NEWER ONE ARCHIVED: NOT ASKED IS WRONG; '; end if;
  begin perform public.agent_person_link_resolve(lk, true); bad := bad + 1; out := out || 'R4 JOINING AN ARCHIVED NEWER RECORD WAS ALLOWED; '; exception when others then if position('is archived, so the two can''t be joined' in sqlerrm) > 0 then out := out || 'r4 joining an archived newer record: refused; '; good := good + 1; else bad := bad + 1; out := out || 'R4 JOINING AN ARCHIVED NEWER RECORD FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  perform public.agent_person_restore(a2); perform public.agent_person_link_resolve(lk, true);
  if coalesce(((select archived_at is not null from public.crm_contacts where id = a2) and (select archived_at is null from public.crm_contacts where id = a1)), false) then out := out || 'r4 both back: joined; '; good := good + 1; else bad := bad + 1; out := out || 'R4 BOTH BACK: JOINED IS WRONG; '; end if;
  -- a might sell question lives on its lead: not asked there either; quick capture's own is listed as always
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvarl","phone":"021 000 0754"}'); a1 := (r->>'contact_id')::uuid;
  r := public.agent_met_save('{"how":"Event","who":"Might sell","name":"Rvarl","phone":"021 000 0754"}'); a2 := (r->>'contact_id')::uuid; lid := (r->>'lead_id')::uuid;
  if coalesce((r->>'doubt' is not null and jsonb_array_length(public.agent_lead_get(lid)->'doubts') = 1), false) then out := out || 'r4 a might sell question is asked on its lead; '; good := good + 1; else bad := bad + 1; out := out || 'R4 A MIGHT SELL QUESTION IS ASKED ON ITS LEAD IS WRONG; '; end if;
  perform public.agent_person_archive(a1);
  if coalesce((jsonb_array_length(public.agent_lead_get(lid)->'doubts') = 0), false) then out := out || 'r4 the other one archived: its lead doesn''t ask; '; good := good + 1; else bad := bad + 1; out := out || 'R4 THE OTHER ONE ARCHIVED: ITS LEAD DOESN''T ASK IS WRONG; '; end if;
  select id into lk from public.person_links where source = 'lead' and source_id = lid;
  begin perform public.agent_person_link_resolve(lk, true); bad := bad + 1; out := out || 'R4 A MIGHT SELL JOIN ONTO AN ARCHIVED RECORD WAS ALLOWED; '; exception when others then if position('is archived, so the two can''t be joined' in sqlerrm) > 0 then out := out || 'r4 a might sell join onto an archived record: refused; '; good := good + 1; else bad := bad + 1; out := out || 'R4 A MIGHT SELL JOIN ONTO AN ARCHIVED RECORD FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  perform public.agent_person_restore(a1);
  if coalesce((jsonb_array_length(public.agent_lead_get(lid)->'doubts') = 1), false) then out := out || 'r4 brought back: its lead asks again; '; good := good + 1; else bad := bad + 1; out := out || 'R4 BROUGHT BACK: ITS LEAD ASKS AGAIN IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvarq","phone":"021 000 0755"}'); a1 := (r->>'contact_id')::uuid;
  j := public.agent_lead_create('{"kind":"seller","place":"Rbvale","name":"Rvarq","phone":"021 000 0755"}'); perform public.agent_person_archive(a1);
  if coalesce((jsonb_array_length(public.agent_lead_get((j->>'id')::uuid)->'doubts') = 1), false) then out := out || 'r4 quick capture''s own question is listed as today; '; good := good + 1; else bad := bad + 1; out := out || 'R4 QUICK CAPTURE''S OWN QUESTION IS LISTED AS TODAY IS WRONG; '; end if;
  -- the one asked about is itself joined to a third (quick capture's own question): the meeting asks about the one kept
  j := public.agent_lead_create('{"kind":"seller","place":"Rbvale","name":"Rvtri","phone":"021 000 0744"}'); a1 := (j->'person'->>'contact_id')::uuid;
  j := public.agent_lead_create('{"kind":"seller","place":"Rbvale","name":"Rvtri","phone":"021 000 0744"}'); a2 := (j->'person'->>'contact_id')::uuid;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvtri","phone":"021 000 0744"}'); a3 := (r->>'contact_id')::uuid; update public.person_links set doubt_contact_id = a2 where source = 'met' and source_id = (r->>'id')::uuid;
  perform public.agent_person_link_resolve((select id from public.person_links where source = 'lead' and source_id = (j->>'id')::uuid), true);
  if coalesce(((select q->>'other_id' = a1::text from jsonb_array_elements(public.agent_met_doubts(a3)) q)), false) then out := out || 'r4 the one asked about was joined: it asks about the one kept; '; good := good + 1; else bad := bad + 1; out := out || 'R4 THE ONE ASKED ABOUT WAS JOINED: IT ASKS ABOUT THE ONE KEPT IS WRONG; '; end if;

  -- ── R5. a yes is never recorded over a no ──
  -- marked do not contact, the same number under another name
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, status) values ('person', 'Rvdnc', 'lead', 'unknown', 'do_not_contact') returning id into a1;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got) values (a1, 'mobile', '021 000 0745', true, 'lead', 'given');
  r := public.agent_met_save('{"how":"Event","who":"Just met","sit":["Happy to get updates"],"name":"Rvann","phone":"021 000 0745"}');
  if coalesce((r->>'consent' = 'kept_out' and (select marketing_consent = 'unknown' from public.crm_contacts where id = (r->>'contact_id')::uuid)), false) then out := out || 'r5 do not contact on the same number; '; good := good + 1; else bad := bad + 1; out := out || 'R5 DO NOT CONTACT ON THE SAME NUMBER IS WRONG; '; end if;
  -- themselves: a way to reach them ticked opted out
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvout","address":"35 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got) values (a1, 'email', 'rvout@example.test', true, 'lead', 'given') returning id into lk; perform public.contact_method_optout(a1, lk, true);
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","sit":["Happy to get updates"],"name":"Rvout","address":"35 Rbchip Street, Rbvale"}');
  if coalesce((r->>'contact_id' = a1::text and r->>'consent' = 'kept_out' and (select marketing_consent = 'unknown' from public.crm_contacts where id = a1)), false) then out := out || 'r5 their own email ticked opted out; '; good := good + 1; else bad := bad + 1; out := out || 'R5 THEIR OWN EMAIL TICKED OPTED OUT IS WRONG; '; end if;
  update public.crm_contact_methods set opted_out_at = null where id = lk; update public.crm_contacts set status = 'do_not_contact' where id = a1;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","sit":["Happy to get updates"],"name":"Rvout","address":"35 Rbchip Street, Rbvale"}');
  if coalesce((r->>'consent' = 'kept_out' and (select marketing_consent = 'unknown' from public.crm_contacts where id = a1)), false) then out := out || 'r5 marked do not contact themselves; '; good := good + 1; else bad := bad + 1; out := out || 'R5 MARKED DO NOT CONTACT THEMSELVES IS WRONG; '; end if;
  -- two others with that first name: the second one said no, by each of the three ways
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, created_at) values ('person', 'Rvtwin', 'lead', 'unknown', now() - interval '2 days'); insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, created_at) values ('person', 'Rvtwin', 'lead', 'opted_out', now() - interval '1 day') returning id into a2;
  r := public.agent_met_save('{"how":"Event","who":"Just met","sit":["Happy to get updates"],"name":"Rvtwin"}');
  if coalesce((r->>'doubt_contact' is distinct from a2::text and r->>'consent' = 'kept_out' and (select marketing_consent = 'unknown' from public.crm_contacts where id = (r->>'contact_id')::uuid)), false) then out := out || 'r5 the second of two with that name said no; '; good := good + 1; else bad := bad + 1; out := out || 'R5 THE SECOND OF TWO WITH THAT NAME SAID NO IS WRONG; '; end if;
  update public.crm_contacts set marketing_consent = 'unknown', status = 'do_not_contact' where id = a2;
  if coalesce((public.agent_met_save('{"how":"Event","who":"Just met","sit":["Happy to get updates"],"name":"Rvtwin"}')->>'consent' = 'kept_out'), false) then out := out || 'r5 the second is do not contact; '; good := good + 1; else bad := bad + 1; out := out || 'R5 THE SECOND IS DO NOT CONTACT IS WRONG; '; end if;
  update public.crm_contacts set status = 'active' where id = a2; insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got, opted_out_at) values (a2, 'email', 'rvtwin@example.test', true, 'lead', 'given', now());
  r := public.agent_met_save('{"how":"Event","who":"Just met","sit":["Happy to get updates"],"name":"Rvtwin"}');
  if coalesce((r->>'consent' = 'kept_out'), false) then out := out || 'r5 the second has an email opted out; '; good := good + 1; else bad := bad + 1; out := out || 'R5 THE SECOND HAS AN EMAIL OPTED OUT IS WRONG; '; end if;
  update public.crm_contact_methods set opted_out_at = null where contact_id = a2;
  r := public.agent_met_save('{"how":"Event","who":"Just met","sit":["Happy to get updates"],"name":"Rvtwin"}');
  if coalesce((r->>'consent' = 'yes' and (select marketing_consent = 'opted_in' from public.crm_contacts where id = (r->>'contact_id')::uuid)), false) then out := out || 'r5 nobody said no: the yes is recorded; '; good := good + 1; else bad := bad + 1; out := out || 'R5 NOBODY SAID NO: THE YES IS RECORDED IS WRONG; '; end if;
  -- the same number on a record he archived: their no still counts; and the same rule at his desk
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvold2","phone":"021 000 0746"}'); a1 := (r->>'contact_id')::uuid; perform public.agent_contact_save(a1, '{"consent":{"state":"opted_out","how":"Rb"}}'); perform public.agent_person_archive(a1);
  r := public.agent_met_save('{"how":"Event","who":"Just met","sit":["Happy to get updates"],"name":"Rvnew2","phone":"021 000 0746"}');
  if coalesce((r->>'consent' = 'kept_out'), false) then out := out || 'r5 a no on an archived record with that number; '; good := good + 1; else bad := bad + 1; out := out || 'R5 A NO ON AN ARCHIVED RECORD WITH THAT NUMBER IS WRONG; '; end if;
  update public.crm_contacts set marketing_consent = 'opted_out' where id = a2;
  r := public.agent_met_save('{"how":"Door knock","who":"Just met","phone":"021 000 0747"}'); r := public.agent_met_add((r->>'id')::uuid, '{"name":"Rvtwin","sit":["Happy to get updates"]}');
  if coalesce((r->>'consent' = 'kept_out'), false) then out := out || 'r5 to tidy keeps the same rule; '; good := good + 1; else bad := bad + 1; out := out || 'R5 TO TIDY KEEPS THE SAME RULE IS WRONG; '; end if;

  -- ── R6. done clears every meeting of that person ──
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rvdon', 'address', '36 Rbchip Street, Rbvale', 'at', now() - interval '3 days')); a1 := (r->>'contact_id')::uuid; t1 := (r->>'id')::uuid;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvdon","address":"36 Rbchip Street, Rbvale"}'); t2 := (r->>'id')::uuid;
  perform public.agent_met_tidied((select (q->>'id')::uuid from jsonb_array_elements(public.agent_met_tidy()) q where q->>'contact_id' = a1::text), true);
  if coalesce((r->>'contact_id' = a1::text and not exists (select 1 from jsonb_array_elements(public.agent_met_tidy()) q where q->>'contact_id' = a1::text) and (select count(*) = 2 from public.crm_communications where id in (t1, t2) and met_tidied_at is not null)), false) then out := out || 'r6 one done clears both meetings; '; good := good + 1; else bad := bad + 1; out := out || 'R6 ONE DONE CLEARS BOTH MEETINGS IS WRONG; '; end if;
  perform public.agent_met_tidied(t2, false);
  if coalesce(((select count(*) = 2 from public.crm_communications where id in (t1, t2) and met_tidied_at is null)), false) then out := out || 'r6 undone: both back; '; good := good + 1; else bad := bad + 1; out := out || 'R6 UNDONE: BOTH BACK IS WRONG; '; end if;

  -- ══ part 2 (25 December 2026) ══
  -- ── P1. met living at a home, and later "They own it" there: the owner, and no longer "lives there" ──
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwown","address":"40 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  if coalesce(((select role = 'occupier' and is_current from public.crm_property_links where contact_id = a1) and jsonb_array_length(public.agent_met_about(a1)->'lives') = 1), false) then out := out || 'p1 met living there; '; good := good + 1; else bad := bad + 1; out := out || 'P1 MET LIVING THERE IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwown","address":"40 Rbchip Street, Rbvale","owns":true}');
  if coalesce((r->>'contact_id' = a1::text and (select is_current and source = 'relab_tim' from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and (select not is_current and ended_on = today and source = 'met' from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'occupier')), false) then out := out || 'p1 they own it: the owner link made, the lives there link ended and kept; '; good := good + 1; else bad := bad + 1; out := out || 'P1 THEY OWN IT: THE OWNER LINK MADE, THE LIVES THERE LINK ENDED AND KEPT IS WRONG; '; end if;
  if coalesce((jsonb_array_length(public.agent_met_about(a1)->'lives') = 0 and (select count(*) = 1 from jsonb_array_elements(public.agent_person_get(a1)->'owns') q where (q->>'is_current')::boolean)), false) then out := out || 'p1 their page says owns, not lives; '; good := good + 1; else bad := bad + 1; out := out || 'P1 THEIR PAGE SAYS OWNS, NOT LIVES IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwown","address":"40 Rbchip Street, Rbvale"}');
  if coalesce(((select not is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'occupier') and (select is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner')), false) then out := out || 'p1 met again without the tick: still the owner only; '; good := good + 1; else bad := bad + 1; out := out || 'P1 MET AGAIN WITHOUT THE TICK: STILL THE OWNER ONLY IS WRONG; '; end if;
  -- another home of theirs, and somebody else living at this one, are left as they are
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwlodger","address":"40 Rbchip Street, Rbvale"}'); a2 := (r->>'contact_id')::uuid;
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rwown', 'property_id', pid, 'owns', true));
  if coalesce((jsonb_array_length(public.agent_met_about(a2)->'lives') = 1), false) then out := out || 'p1 somebody else living there still lives there; '; good := good + 1; else bad := bad + 1; out := out || 'P1 SOMEBODY ELSE LIVING THERE STILL LIVES THERE IS WRONG; '; end if;
  -- the same when they might sell it (the lead makes them the owner), and when he types on their page that they own it
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwsell","address":"41 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Rwsell","address":"41 Rbchip Street, Rbvale"}');
  if coalesce((r->>'contact_id' = a1::text and (select is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and (select not is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'occupier')), false) then out := out || 'p1 might sell where they were living: the owner only; '; good := good + 1; else bad := bad + 1; out := out || 'P1 MIGHT SELL WHERE THEY WERE LIVING: THE OWNER ONLY IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwpage","address":"42 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid;
  perform public.agent_contact_owns(a1, '{"address":"42 Rbchip Street, Rbvale","current":true}');
  if coalesce((jsonb_array_length(public.agent_met_about(a1)->'lives') = 0), false) then out := out || 'p1 marked the owner on their page: not listed as living there; '; good := good + 1; else bad := bad + 1; out := out || 'P1 MARKED THE OWNER ON THEIR PAGE: NOT LISTED AS LIVING THERE IS WRONG; '; end if;
  -- and when two records are joined, one living there and one owning it
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwjoin","phone":"021 000 0760","address":"43 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  r := public.agent_met_save('{"how":"Event","who":"Neighbour","name":"Rwjoin","phone":"021 000 0761","address":"43 Rbchip Street, Rbvale","owns":true}'); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid; perform public.agent_person_link_resolve(lk, true);
  if coalesce((a1 <> a2 and (select is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and (select not is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'occupier')), false) then out := out || 'p1 joined onto the owner''s record: the owner only; '; good := good + 1; else bad := bad + 1; out := out || 'P1 JOINED ONTO THE OWNER''S RECORD: THE OWNER ONLY IS WRONG; '; end if;
  -- ── P2. every list on Comparables and the First visit can be edited, and no home changes ──
  for x in select unnest(array['comp_lifted', 'comp_held', 'room_features', 'ideal_for', 'property_type', 'title_type', 'cladding', 'roofing', 'insulation', 'flooring', 'glazing', 'levels', 'extra_spaces', 'chattels_std', 'chattels_featured', 'chattels_removed', 'outdoor', 'outlook']) loop
    perform public.agent_tap_hide(x, 'Rb p2 standard', true); perform public.agent_tap_extra(x, 'Rb p2 own', true); perform public.agent_tap_rename(x, 'Rb p2 own', 'Rb p2 named');
  end loop;
  if coalesce(((select count(*) filter (where hidden and item = 'Rb p2 standard' and archived_at is null) = 18 and count(*) filter (where not hidden and item = 'Rb p2 named' and archived_at is null) = 18 and count(*) filter (where item = 'Rb p2 own' and archived_at is not null) = 18 from public.tap_list_extras where item like 'Rb p2 %')), false) then out := out || 'p2 every list takes a hide, one of his own and a new name; '; good := good + 1; else bad := bad + 1; out := out || 'P2 EVERY LIST TAKES A HIDE, ONE OF HIS OWN AND A NEW NAME IS WRONG; '; end if;
  begin perform public.agent_tap_hide('pType', 'House', true); bad := bad + 1; out := out || 'P2 A LIST NAME WITH A CAPITAL, AS EVER WAS ALLOWED; '; exception when others then if position('Not a list' in sqlerrm) > 0 then out := out || 'p2 a list name with a capital, as ever: refused; '; good := good + 1; else bad := bad + 1; out := out || 'P2 A LIST NAME WITH A CAPITAL, AS EVER FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;

  -- ══ review 2 (25 December 2026) ══
  -- ── S1. same person never leaves a home with no owner ──
  -- Tim marked it no longer owned on the record he had; met again under another number, "They own it"
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwtim","phone":"021 000 0770","address":"50 Rbchip Street, Rbvale","owns":true}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  perform public.agent_contact_owns(a1, '{"address":"50 Rbchip Street, Rbvale","current":false,"notes":"Rb sold it"}');
  r := public.agent_met_save('{"how":"Event","who":"Neighbour","name":"Rwtim","phone":"021 000 0771","address":"50 Rbchip Street, Rbvale","owns":true}'); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid; j := public.agent_person_link_resolve(lk, true);
  if coalesce((a1 <> a2 and (select archived_at is not null from public.crm_contacts where id = a2) and (select is_current and ended_on is null and source = 'relab_tim' and notes = 'Rb sold it' from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner')), false) then out := out || 's1 marked no longer owned, met as the owner: they own it again; '; good := good + 1; else bad := bad + 1; out := out || 'S1 MARKED NO LONGER OWNED, MET AS THE OWNER: THEY OWN IT AGAIN IS WRONG; '; end if;
  if coalesce(((select count(*) = 1 from public.crm_property_links where property_id = pid and role = 'owner' and is_current) and exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Potential seller') and j->'said' = '{"file_ended":[],"ended_since":[],"tag_off":false,"emails_no":false}'::jsonb), false) then out := out || 's1 one owner, still a potential seller, nothing else to tell him; '; good := good + 1; else bad := bad + 1; out := out || 'S1 ONE OWNER, STILL A POTENTIAL SELLER, NOTHING ELSE TO TELL HIM IS WRONG; '; end if;
  if coalesce(((select what = 'owns_add' and label like 'What they own changed: %' and not (before->>'is_current')::boolean and (after->>'is_current')::boolean from public.crm_contact_changes where contact_id = a1 order by at desc limit 1)), false) then out := out || 's1 and it is kept as a change; '; good := good + 1; else bad := bad + 1; out := out || 'S1 AND IT IS KEPT AS A CHANGE IS WRONG; '; end if;
  -- the same, when the newer one might sell it (the question is on the lead)
  perform public.agent_contact_owns(a1, '{"address":"50 Rbchip Street, Rbvale","current":false}');
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Rwtim","phone":"021 000 0772","address":"50 Rbchip Street, Rbvale"}'); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'lead_id')::uuid; perform public.agent_person_link_resolve(lk, true);
  if coalesce((a1 <> a2 and (select is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and (select count(*) = 1 from public.crm_property_links where property_id = pid and role = 'owner' and is_current) and (select contact_id = a1 from public.leads where id = (r->>'lead_id')::uuid)), false) then out := out || 's1 a might sell joined onto it: the owner, with the lead; '; good := good + 1; else bad := bad + 1; out := out || 'S1 A MIGHT SELL JOINED ONTO IT: THE OWNER, WITH THE LEAD IS WRONG; '; end if;
  -- a lead whose main person was changed to someone else
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Rwmove","phone":"021 000 0773","address":"51 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid; lid := (r->>'lead_id')::uuid;
  perform public.agent_lead_person(lid, '{"as":"main","name":"Rwother"}');
  if coalesce(((select not is_current and source = 'lead' from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner')), false) then out := out || 's1 the lead went to someone else: their link ended; '; good := good + 1; else bad := bad + 1; out := out || 'S1 THE LEAD WENT TO SOMEONE ELSE: THEIR LINK ENDED IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwmove","phone":"021 000 0773","address":"51 Rbchip Street, Rbvale","owns":true}'); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid; perform public.agent_person_link_resolve(lk, true);
  if coalesce((a1 <> a2 and (select archived_at is not null from public.crm_contacts where id = a2) and (select is_current and ended_on is null and source = 'relab_tim' from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner')), false) then out := out || 's1 met since as the owner: they own it, as tim was told; '; good := good + 1; else bad := bad + 1; out := out || 'S1 MET SINCE AS THE OWNER: THEY OWN IT, AS TIM WAS TOLD IS WRONG; '; end if;
  if coalesce(((select contact_id <> a1 from public.leads where id = lid) and not exists (select 1 from public.lead_people where lead_id = lid and contact_id = a1)), false) then out := out || 's1 and the lead stays with the other person; '; good := good + 1; else bad := bad + 1; out := out || 'S1 AND THE LEAD STAYS WITH THE OTHER PERSON IS WRONG; '; end if;
  -- the same without a join: met again on the record a lead had moved off
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwback","address":"52 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Rwback","address":"52 Rbchip Street, Rbvale"}'); perform public.agent_lead_person((r->>'lead_id')::uuid, '{"as":"main","name":"Rwother"}');
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwback","address":"52 Rbchip Street, Rbvale","owns":true}');
  if coalesce((r->>'contact_id' = a1::text and (select is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner')), false) then out := out || 's1 the same when the meeting goes straight onto their record; '; good := good + 1; else bad := bad + 1; out := out || 'S1 THE SAME WHEN THE MEETING GOES STRAIGHT ONTO THEIR RECORD IS WRONG; '; end if;
  -- a property file ended it: it stays ended, no "Potential seller" from this meeting alone, and the answer says so
  insert into public.properties (address) values ('53 Rbchip Street, Rbvale') returning id into fpid;
  insert into public.property_people (property_id, legal_name, role, position) values (fpid, 'Rwfile', 'owner', 1) returning id, contact_id into t1, a1; update public.property_people set role = 'former' where id = t1;
  if coalesce(((select not is_current and source = 'property_people' from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner')), false) then out := out || 's1 the file says they are a former owner; '; good := good + 1; else bad := bad + 1; out := out || 'S1 THE FILE SAYS THEY ARE A FORMER OWNER IS WRONG; '; end if;
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rwfile', 'phone', '021 000 0774', 'property_id', fpid, 'owns', true)); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid; j := public.agent_person_link_resolve(lk, true);
  if coalesce((a1 <> a2 and (select archived_at is not null from public.crm_contacts where id = a2) and (select not is_current and ended_on is not null from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner')), false) then out := out || 's1 a file ended it: joined, and it stays ended; '; good := good + 1; else bad := bad + 1; out := out || 'S1 A FILE ENDED IT: JOINED, AND IT STAYS ENDED IS WRONG; '; end if;
  if coalesce((j->'said' = '{"file_ended":["53 Rbchip Street, Rbvale"],"ended_since":[],"tag_off":true,"emails_no":false}'::jsonb and not exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Potential seller') and exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Neighbour')), false) then out := out || 's1 the two disagree: said, and not a potential seller; the other chips come; '; good := good + 1; else bad := bad + 1; out := out || 'S1 THE TWO DISAGREE: SAID, AND NOT A POTENTIAL SELLER; THE OTHER CHIPS COME IS WRONG; '; end if;
  -- met there again, on their own record
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rwfile', 'phone', '021 000 0774', 'property_id', fpid, 'owns', true));
  if coalesce((r->>'contact_id' = a1::text and r->'file_ended' = '["53 Rbchip Street, Rbvale"]'::jsonb and not (r->>'potential_seller')::boolean and not (select is_current from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner')
    and not exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Potential seller')), false) then out := out || 's1 met again as its owner: the file stands, and the answer says so; '; good := good + 1; else bad := bad + 1; out := out || 'S1 MET AGAIN AS ITS OWNER: THE FILE STANDS, AND THE ANSWER SAYS SO IS WRONG; '; end if;
  -- the same through a lead's question, whose own line would open it again
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Might sell', 'name', 'Rwfile', 'phone', '021 000 0775', 'property_id', fpid)); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'lead_id')::uuid; j := public.agent_person_link_resolve(lk, true);
  if coalesce((a1 <> a2 and (select contact_id = a1 from public.leads where id = (r->>'lead_id')::uuid) and (select not is_current from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner') and j->'said'->'file_ended' = '["53 Rbchip Street, Rbvale"]'::jsonb), false) then out := out || 's1 a might sell question there: the file stands, and it is said; '; good := good + 1; else bad := bad + 1; out := out || 'S1 A MIGHT SELL QUESTION THERE: THE FILE STANDS, AND IT IS SAID IS WRONG; '; end if;
  -- the tag stays when it didn't come only from that meeting: another home, or one he had added himself
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rwfile', 'phone', '021 000 0776', 'property_id', fpid, 'owns', true)); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  r := public.agent_met_save(jsonb_build_object('how', 'Event', 'who', 'Neighbour', 'name', 'Rwfile', 'phone', '021 000 0776', 'property_id', fpid)); update public.crm_communications set met = met || '{"place":"Rbvale"}', met_said = met_said || '{"potential_seller":true}' where id = (r->>'id')::uuid; update public.crm_communication_links set property_id = null where communication_id = (r->>'id')::uuid;
  j := public.agent_person_link_resolve(lk, true);
  if coalesce((r->>'contact_id' = a2::text and not (j->'said'->>'tag_off')::boolean and exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Potential seller')), false) then out := out || 's1 they told him about another home too: still a potential seller; '; good := good + 1; else bad := bad + 1; out := out || 'S1 THEY TOLD HIM ABOUT ANOTHER HOME TOO: STILL A POTENTIAL SELLER IS WRONG; '; end if;
  perform public.agent_person_tag(a1, 'Potential seller', false);
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rwfile', 'phone', '021 000 0777', 'property_id', fpid, 'owns', true)); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  update public.crm_contact_tags set created_at = now() - interval '1 day' where contact_id = a2; j := public.agent_person_link_resolve(lk, true);
  if coalesce((not (j->'said'->>'tag_off')::boolean and exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Potential seller')), false) then out := out || 's1 one he had added himself before the meeting: kept; '; good := good + 1; else bad := bad + 1; out := out || 'S1 ONE HE HAD ADDED HIMSELF BEFORE THE MEETING: KEPT IS WRONG; '; end if;
  -- Tim's own ended link where the file has them as a former owner
  insert into public.properties (address) values ('54 Rbchip Street, Rbvale') returning id into fpid;
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rwform', 'phone', '021 000 0778', 'property_id', fpid, 'owns', true)); a1 := (r->>'contact_id')::uuid; perform public.agent_contact_owns(a1, '{"address":"54 Rbchip Street, Rbvale","current":false}');
  insert into public.property_people (property_id, legal_name, role, position, name_from) values (fpid, 'Rwform', 'former', 1, 'appraisal') returning contact_id into a3;
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Might sell', 'name', 'Rwform', 'phone', '021 000 0779', 'property_id', fpid)); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'lead_id')::uuid; j := public.agent_person_link_resolve(lk, true);
  if coalesce((a3 = a1 and a2 <> a1 and (select not is_current and source = 'relab_tim' from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner') and j->'said'->'file_ended' = '["54 Rbchip Street, Rbvale"]'::jsonb), false) then out := out || 's1 his own ended link, and the file says former: it stays ended; '; good := good + 1; else bad := bad + 1; out := out || 'S1 HIS OWN ENDED LINK, AND THE FILE SAYS FORMER: IT STAYS ENDED IS WRONG; '; end if;

  -- ── S2. someone with no name is known by a home they own or live in, never by one they only looked at ──
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","address":"55 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid;
  insert into public.crm_property_links (contact_id, property_id, role, is_current, source, created_at) values (a1, fpid, 'enquirer', true, 'tim', now() + interval '1 minute'), (a1, fpid, 'open_home_attendee', true, 'tim', now() + interval '2 minutes');
  if coalesce(((select q->>'place' = '55 Rbchip Street, Rbvale' from jsonb_array_elements(public.agent_people()) q where q->>'id' = a1::text)), false) then out := out || 's2 a viewing since never names them; '; good := good + 1; else bad := bad + 1; out := out || 'S2 A VIEWING SINCE NEVER NAMES THEM IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Event","who":"Buyer","place":"Rbvale"}'); insert into public.crm_property_links (contact_id, property_id, role, is_current, source) values ((r->>'contact_id')::uuid, fpid, 'enquirer', true, 'tim');
  if coalesce(((select q->>'place' = 'Rbvale' from jsonb_array_elements(public.agent_people()) q where q->>'id' = r->>'contact_id')), false) then out := out || 's2 only a viewing: the place they gave him; '; good := good + 1; else bad := bad + 1; out := out || 'S2 ONLY A VIEWING: THE PLACE THEY GAVE HIM IS WRONG; '; end if;

  -- ── S3. a question from a property file, about someone who was also met: all of them joined, or refused and still asked ──
  insert into public.properties (address) values ('56 Rbchip Street, Rbvale') returning id into fpid; insert into public.properties (address) values ('57 Rbchip Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, legal_name, email, role, position) values (pid, 'Rwhal Rbone', 'rwhal@example.test', 'owner', 1) returning contact_id into a1;
  insert into public.property_people (property_id, legal_name, email, role, position) values (fpid, 'Rwsue Rbtwo', 'rwhal@example.test', 'owner', 1) returning id, contact_id into t1, a2;
  select id into lk from public.person_links where source = 'property_people' and source_id = t1;
  if coalesce((a1 <> a2 and (select doubt like 'Same email as another person with a different name%' and doubt_contact_id = a1 from public.person_links where id = lk)), false) then out := out || 's3 a file''s question: the same email, a different name; '; good := good + 1; else bad := bad + 1; out := out || 'S3 A FILE''S QUESTION: THE SAME EMAIL, A DIFFERENT NAME IS WRONG; '; end if;
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'sit', jsonb_build_array('Call back'), 'name', 'Rwsue Rbtwo', 'property_id', fpid));
  if coalesce((r->>'contact_id' = a2::text), false) then out := out || 's3 met on a run since, on the file''s record; '; good := good + 1; else bad := bad + 1; out := out || 'S3 MET ON A RUN SINCE, ON THE FILE''S RECORD IS WRONG; '; end if; j := public.agent_person_link_resolve(lk, true);
  if coalesce(((select archived_at is not null and custom->>'joined_to' = a1::text from public.crm_contacts where id = a2) and not exists (select 1 from public.person_links where contact_id = a2) and (select contact_id = a1 from public.property_people where id = t1) and (select contact_id = a1 from public.crm_communication_links where communication_id = (r->>'id')::uuid)), false) then out := out || 's3 same person: one person, with the file''s row and the meeting; '; good := good + 1; else bad := bad + 1; out := out || 'S3 SAME PERSON: ONE PERSON, WITH THE FILE''S ROW AND THE MEETING IS WRONG; '; end if;
  if coalesce(((select is_current and source = 'property_people' from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner') and exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Call back') and (j->>'contact_id')::uuid = a1 and j->>'doubt' is null), false) then out := out || 's3 the owner on the file, and the chips came; '; good := good + 1; else bad := bad + 1; out := out || 'S3 THE OWNER ON THE FILE, AND THE CHIPS CAME IS WRONG; '; end if;
  -- on another file as well: refused, and still asked
  insert into public.property_people (property_id, legal_name, email, role, position) values (fpid, 'Rwann Rbthree', 'rwhal@example.test', 'owner', 2) returning id, contact_id into t1, a2; select id into lk from public.person_links where source = 'property_people' and source_id = t1;
  perform public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rwann Rbthree', 'property_id', fpid));
  insert into public.person_links (contact_id, source, source_id, property_id, role, matched_by) values (a2, 'prelisting', gen_random_uuid(), pid, 'contact', 'new') returning id into c3;
  begin perform public.agent_person_link_resolve(lk, true); bad := bad + 1; out := out || 'S3 ALSO ON SOMETHING ELSE OF HIS WAS ALLOWED; '; exception when others then if position('The newer record is also on a Questions before we meet, so the two can''t be joined' in sqlerrm) > 0 then out := out || 's3 also on something else of his: refused; '; good := good + 1; else bad := bad + 1; out := out || 'S3 ALSO ON SOMETHING ELSE OF HIS FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  if coalesce(((select doubt is not null and contact_id = a2 and doubt_contact_id = a1 from public.person_links where id = lk) and (select contact_id = a2 from public.property_people where id = t1) and (select archived_at is null from public.crm_contacts where id = a2)), false) then out := out || 's3 nothing moved, and it is still asked; '; good := good + 1; else bad := bad + 1; out := out || 'S3 NOTHING MOVED, AND IT IS STILL ASKED IS WRONG; '; end if;
  -- with no meeting anywhere, a file's question is answered exactly as today: one file is one person, and what else they are on stays
  delete from public.person_links where id = c3;
  insert into public.property_people (property_id, legal_name, email, role, position) values (pid, 'Rwdan Rbsix', 'rwdan@example.test', 'owner', 2) returning contact_id into a1; -- an email of their own: only one record it can ask about
  insert into public.property_people (property_id, legal_name, email, role, position) values (fpid, 'Rwbob Rbfour', 'rwdan@example.test', 'owner', 3) returning id, contact_id into t1, a2; select id into lk from public.person_links where source = 'property_people' and source_id = t1;
  j := public.agent_person_link_resolve(lk, true);
  if coalesce(((select archived_at is not null and not (coalesce(custom, '{}'::jsonb) ? 'joined_to') from public.crm_contacts where id = a2) and not (j ? 'said') and (select contact_id = a1 from public.property_people where id = t1)), false) then out := out || 's3 no meeting: joined as today, the same answer; '; good := good + 1; else bad := bad + 1; out := out || 'S3 NO MEETING: JOINED AS TODAY, THE SAME ANSWER IS WRONG; '; end if;
  insert into public.property_people (property_id, legal_name, email, role, position) values (fpid, 'Rwcat Rbfive', 'rwdan@example.test', 'owner', 4) returning id, contact_id into t1, a2; select id into lk from public.person_links where source = 'property_people' and source_id = t1;
  insert into public.person_links (contact_id, source, source_id, property_id, role, matched_by) values (a2, 'prelisting', gen_random_uuid(), pid, 'contact', 'new'); perform public.agent_person_link_resolve(lk, true);
  if coalesce(((select archived_at is null from public.crm_contacts where id = a2) and (select contact_id = a1 and doubt is null from public.person_links where id = lk)), false) then out := out || 's3 no meeting, on two things: as today; '; good := good + 1; else bad := bad + 1; out := out || 'S3 NO MEETING, ON TWO THINGS: AS TODAY IS WRONG; '; end if;

  -- ── S5. a no that comes across on an address: the headline never says yes ──
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rwyes","phone":"021 000 0780"}'); a1 := (r->>'contact_id')::uuid; perform public.agent_contact_save(a1, '{"consent":{"state":"opted_in","how":"Rb asked"}}');
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rwyes","phone":"021 000 0780"}'); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got, opted_out_at) values (a2, 'email', 'rwyes@example.test', true, 'lead', 'given', now() - interval '3 days');
  j := public.agent_person_link_resolve(lk, true);
  if coalesce(((select marketing_consent = 'opted_out' and consent_source like 'From the record joined on %: no to emails at rwyes@example.test' and (consent_at at time zone 'Pacific/Auckland')::date = ((now() - interval '3 days') at time zone 'Pacific/Auckland')::date from public.crm_contacts where id = a1) and (j->'said'->>'emails_no')::boolean), false) then out := out || 's5 a no at an address over a yes: the headline is no, and it is said; '; good := good + 1; else bad := bad + 1; out := out || 'S5 A NO AT AN ADDRESS OVER A YES: THE HEADLINE IS NO, AND IT IS SAID IS WRONG; '; end if;
  if coalesce(((select opted_out_at is not null from public.crm_contact_methods where contact_id = a1 and kind = 'email') and exists (select 1 from public.crm_contact_changes where contact_id = a1 and what = 'consent' and label like 'Emails from you: Yes to No%')), false) then out := out || 's5 the address keeps its own no, and the change is kept; '; good := good + 1; else bad := bad + 1; out := out || 'S5 THE ADDRESS KEEPS ITS OWN NO, AND THE CHANGE IS KEPT IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rwdnc","phone":"021 000 0781"}'); a1 := (r->>'contact_id')::uuid; perform public.agent_contact_save(a1, '{"consent":{"state":"opted_in","how":"Rb asked"}}');
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rwdnc","phone":"021 000 0781"}'); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid; update public.crm_contacts set status = 'do_not_contact' where id = a2; perform public.agent_person_link_resolve(lk, true);
  if coalesce(((select marketing_consent = 'opted_out' and status = 'do_not_contact' from public.crm_contacts where id = a1)), false) then out := out || 's5 do not contact over a yes: the headline is no; '; good := good + 1; else bad := bad + 1; out := out || 'S5 DO NOT CONTACT OVER A YES: THE HEADLINE IS NO IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rwtxt","phone":"021 000 0782"}'); a1 := (r->>'contact_id')::uuid; perform public.agent_contact_save(a1, '{"consent":{"state":"opted_in","how":"Rb asked"}}');
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rwtxt","phone":"021 000 0782"}'); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid; update public.crm_contact_methods set opted_out_at = now() where contact_id = a2; j := public.agent_person_link_resolve(lk, true);
  if coalesce(((select marketing_consent = 'opted_in' from public.crm_contacts where id = a1) and (select opted_out_at is not null from public.crm_contact_methods where contact_id = a1) and not (j->'said'->>'emails_no')::boolean), false) then out := out || 's5 a no to a number only: their yes to emails stands; '; good := good + 1; else bad := bad + 1; out := out || 'S5 A NO TO A NUMBER ONLY: THEIR YES TO EMAILS STANDS IS WRONG; '; end if;

  -- ══ review 3 (25 December 2026) ══
  -- ── T1. an owner link Tim ended opens again only when the ownership was said after he ended it ──
  -- he marked it sold after the newer meeting (minutes, the same day), and the buyers are on record: still one owner
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rxsold","phone":"021 000 0790","address":"60 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  perform public.agent_contact_owns(a1, '{"address":"60 Rbchip Street, Rbvale"}');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxsold', 'phone', '021 000 0791', 'property_id', pid, 'owns', true, 'at', clock_timestamp())); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  perform public.agent_contact_owns(a1, jsonb_build_object('address', '60 Rbchip Street, Rbvale', 'current', false, 'ended_on', today - 2, 'notes', 'Rb sold'));
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxbuyer', 'phone', '021 000 0792', 'property_id', pid, 'owns', true)); a3 := (r->>'contact_id')::uuid;
  j := public.agent_person_link_resolve(lk, true);
  if coalesce((a1 <> a2 and (select not is_current and ended_on = today - 2 and notes = 'Rb sold' from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and (select count(*) = 1 and bool_and(contact_id = a3) from public.crm_property_links where property_id = pid and role = 'owner' and is_current)), false) then out := out || 't1 sold after that meeting: it stays ended as he left it, and the buyers are the only owners; '; good := good + 1; else bad := bad + 1; out := out || 'T1 SOLD AFTER THAT MEETING: IT STAYS ENDED AS HE LEFT IT, AND THE BUYERS ARE THE ONLY OWNERS IS WRONG; '; end if;
  if coalesce(((select archived_at is not null from public.crm_contacts where id = a2) and j->'said' = '{"file_ended":[],"ended_since":["60 Rbchip Street, Rbvale"],"tag_off":true,"emails_no":false}'::jsonb and not exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Potential seller')), false) then out := out || 't1 joined, he is told, and not a potential seller; '; good := good + 1; else bad := bad + 1; out := out || 'T1 JOINED, HE IS TOLD, AND NOT A POTENTIAL SELLER IS WRONG; '; end if;
  -- the newer meeting reached the records after he ended it, but took place before: kept on the phone. Its own time counts
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rxlate","phone":"021 000 0793","address":"61 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  perform public.agent_contact_owns(a1, '{"address":"61 Rbchip Street, Rbvale"}'); perform public.agent_contact_owns(a1, '{"address":"61 Rbchip Street, Rbvale","current":false}');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxlate', 'phone', '021 000 0794', 'property_id', pid, 'owns', true, 'at', now() - interval '3 hours')); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  j := public.agent_person_link_resolve(lk, true);
  if coalesce((a1 <> a2 and (select not is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and j->'said'->'ended_since' = '["61 Rbchip Street, Rbvale"]'::jsonb), false) then out := out || 't1 a kept meeting from before he ended it: it stays ended, and it is said; '; good := good + 1; else bad := bad + 1; out := out || 'T1 A KEPT MEETING FROM BEFORE HE ENDED IT: IT STAYS ENDED, AND IT IS SAID IS WRONG; '; end if;
  -- the same meeting straight onto his record, late: stays ended, said, no tag; sent twice, the same answer
  r := public.agent_met_save(jsonb_build_object('client_key', 'rb-late-owner', 'how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxlate', 'phone', '021 000 0793', 'property_id', pid, 'owns', true, 'at', now() - interval '2 hours'));
  if coalesce((r->>'contact_id' = a1::text and (select not is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and r->'ended_since' = '["61 Rbchip Street, Rbvale"]'::jsonb and r->'file_ended' = '[]'::jsonb and not (r->>'potential_seller')::boolean and not exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Potential seller')), false) then out := out || 't1 straight onto his record, late: the same; '; good := good + 1; else bad := bad + 1; out := out || 'T1 STRAIGHT ONTO HIS RECORD, LATE: THE SAME IS WRONG; '; end if;
  r := public.agent_met_save(jsonb_build_object('client_key', 'rb-late-owner', 'how', 'Door knock', 'who', 'Neighbour'));
  if coalesce(((r->>'already_saved')::boolean and r->'ended_since' = '["61 Rbchip Street, Rbvale"]'::jsonb), false) then out := out || 't1 sent twice: the same answer; '; good := good + 1; else bad := bad + 1; out := out || 'T1 SENT TWICE: THE SAME ANSWER IS WRONG; '; end if;
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxlate', 'phone', '021 000 0793', 'property_id', pid, 'owns', true, 'at', clock_timestamp()));
  if coalesce(((select is_current and ended_on is null from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and r->'ended_since' = '[]'::jsonb and (r->>'potential_seller')::boolean), false) then out := out || 't1 told him again since: they own it again; '; good := good + 1; else bad := bad + 1; out := out || 'T1 TOLD HIM AGAIN SINCE: THEY OWN IT AGAIN IS WRONG; '; end if;
  -- nothing says when it was ended but the row itself, at the very same moment: it can''t be told, so it stays ended
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rxtell","phone":"021 000 0795","address":"62 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  insert into public.crm_property_links (contact_id, property_id, role, is_current, ended_on, source) values (a1, pid, 'owner', false, today - 30, 'relab_tim');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxtell', 'phone', '021 000 0795', 'property_id', pid, 'owns', true, 'at', now()));
  if coalesce(((select not is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and jsonb_array_length(r->'ended_since') = 1), false) then out := out || 't1 it can''t be told which came first: it stays ended; '; good := good + 1; else bad := bad + 1; out := out || 'T1 IT CAN''T BE TOLD WHICH CAME FIRST: IT STAYS ENDED IS WRONG; '; end if;
  -- a sale he noted ahead (it ends next month): told before that day that they own it changes nothing
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rxahead","phone":"021 000 0796","address":"63 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  perform public.agent_contact_owns(a1, jsonb_build_object('address', '63 Rbchip Street, Rbvale', 'ended_on', today + 30));
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxahead', 'phone', '021 000 0796', 'property_id', pid, 'owns', true));
  if coalesce(((select not is_current and ended_on = today + 30 from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner')), false) then out := out || 't1 ends on a day still to come: it stays as he put it; '; good := good + 1; else bad := bad + 1; out := out || 'T1 ENDS ON A DAY STILL TO COME: IT STAYS AS HE PUT IT IS WRONG; '; end if;
  -- Tim typed it on the newer record's page after he ended the kept one: that is the newer word, though they met long before
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rxhand","phone":"021 000 0797","address":"64 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  perform public.agent_contact_owns(a1, '{"address":"64 Rbchip Street, Rbvale","current":false}');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxhand', 'phone', '021 000 0798', 'property_id', pid, 'owns', true, 'at', now() - interval '9 days')); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  perform public.agent_contact_owns(a2, '{"address":"64 Rbchip Street, Rbvale","notes":"Rb asked again"}'); j := public.agent_person_link_resolve(lk, true);
  if coalesce((a1 <> a2 and (select is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and j->'said'->'ended_since' = '[]'::jsonb), false) then out := out || 't1 typed on the newer record since: they own it; '; good := good + 1; else bad := bad + 1; out := out || 'T1 TYPED ON THE NEWER RECORD SINCE: THEY OWN IT IS WRONG; '; end if;
  -- two joins in a row: opening a link again in the first is not a newer word in the second
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rxchain","phone":"021 000 0799","address":"65 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid; perform public.agent_contact_owns(a1, '{"address":"65 Rbchip Street, Rbvale"}');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxchain', 'phone', '021 000 0800', 'property_id', pid)); a2 := (r->>'contact_id')::uuid; select id into c1 from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  perform public.agent_contact_owns(a2, '{"address":"65 Rbchip Street, Rbvale","current":false}');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxchain', 'phone', '021 000 0801', 'property_id', pid, 'owns', true, 'at', clock_timestamp())); a3 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  perform public.agent_contact_owns(a1, '{"address":"65 Rbchip Street, Rbvale","current":false}'); update public.person_links set doubt = 'Rb', doubt_contact_id = a2 where id = lk; update public.person_links set doubt = 'Rb', doubt_contact_id = a1 where id = c1;
  perform public.agent_person_link_resolve(lk, true); if coalesce(((select is_current from public.crm_property_links where contact_id = a2 and property_id = pid and role = 'owner')), false) then out := out || 't1 the first join: said after that one ended, so it opens; '; good := good + 1; else bad := bad + 1; out := out || 'T1 THE FIRST JOIN: SAID AFTER THAT ONE ENDED, SO IT OPENS IS WRONG; '; end if;
  j := public.agent_person_link_resolve(c1, true);
  if coalesce(((select not is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and j->'said'->'ended_since' = '["65 Rbchip Street, Rbvale"]'::jsonb), false) then out := out || 't1 the second join: said before this one ended, so it stays; '; good := good + 1; else bad := bad + 1; out := out || 'T1 THE SECOND JOIN: SAID BEFORE THIS ONE ENDED, SO IT STAYS IS WRONG; '; end if;
  -- a might sell met before the kept record's lead went to someone else: the lead's own join would open a lead's link again
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Rxlead","phone":"021 000 0802","address":"66 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid; perform public.agent_lead_person((r->>'lead_id')::uuid, '{"as":"main","name":"Rwother"}');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Might sell', 'name', 'Rxlead', 'phone', '021 000 0802', 'property_id', pid, 'at', now() - interval '4 days')); a2 := (r->>'contact_id')::uuid; lid := (r->>'lead_id')::uuid; select id into lk from public.person_links where source = 'lead' and source_id = lid;
  if a1 = a2 or lk is null or (select doubt is null from public.person_links where id = lk) then raise exception 'STOPPED: t1 needs a question on that lead'; end if;
  j := public.agent_person_link_resolve(lk, true);
  if coalesce(((select not is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and (select contact_id = a1 from public.leads where id = lid) and j->'said'->'ended_since' = '["66 Rbchip Street, Rbvale"]'::jsonb), false) then out := out || 't1 a might sell from before: the lead comes, the link stays ended; '; good := good + 1; else bad := bad + 1; out := out || 'T1 A MIGHT SELL FROM BEFORE: THE LEAD COMES, THE LINK STAYS ENDED IS WRONG; '; end if;

  -- ── T5. "Potential seller" stays while they own another home now, on either record ──
  for x in select unnest(array['newer', 'kept', 'none']) loop
    n := case x when 'newer' then 70 when 'kept' then 72 else 74 end;
    insert into public.properties (address) values (n || ' Rbchip Street, Rbvale') returning id into fpid; insert into public.property_people (property_id, legal_name, role, position) values (fpid, 'Rxtwo' || x, 'owner', 1) returning id, contact_id into t1, a1; update public.property_people set role = 'former' where id = t1;
    r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxtwo' || x, 'phone', '021 000 08' || (n - 60), 'property_id', fpid, 'owns', true)); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
    perform public.agent_contact_owns(case x when 'kept' then a1 else a2 end, jsonb_build_object('address', (n + 1) || ' Rbchip Street, Rbvale', 'current', x <> 'none')); j := public.agent_person_link_resolve(lk, true);
    if coalesce((a1 <> a2 and (select not is_current from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner') and (j->'said'->>'tag_off')::boolean = (x = 'none') and (x <> 'none') = exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Potential seller')), false) then out := out || 't5 another home owned now, on the newer, on the kept, then on neither; '; good := good + 1; else bad := bad + 1; out := out || 'T5 ANOTHER HOME OWNED NOW, ON THE NEWER, ON THE KEPT, THEN ON NEITHER IS WRONG; '; end if;
  end loop;

  -- ── T4. a link a property file holds is never an undoable change ──
  insert into public.properties (address) values ('76 Rbchip Street, Rbvale') returning id into fpid;
  insert into public.property_people (property_id, legal_name, email, role, position) values (fpid, 'Rxhal Rbone', 'rxhal@example.test', 'owner', 1) returning id, contact_id into t1, a1; update public.property_people set role = 'former' where id = t1;
  insert into public.property_people (property_id, legal_name, email, role, position) values (fpid, 'Rxsue Rbtwo', 'rxhal@example.test', 'owner', 2) returning id, contact_id into t2, a2; select id into lk from public.person_links where source = 'property_people' and source_id = t2;
  perform public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxsue Rbtwo', 'property_id', fpid, 'owns', true)); j := public.agent_person_link_resolve(lk, true);
  if coalesce((a1 <> a2 and (select is_current and source = 'property_people' from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner') and not exists (select 1 from public.crm_contact_changes where contact_id = a1 and what = 'owns_add') and j->'said'->'file_ended' = '[]'::jsonb and j->'said'->'ended_since' = '[]'::jsonb), false) then out := out || 't4 the file says they own it: open again, with nothing to undo; '; good := good + 1; else bad := bad + 1; out := out || 'T4 THE FILE SAYS THEY OWN IT: OPEN AGAIN, WITH NOTHING TO UNDO IS WRONG; '; end if;
  -- the same where the ended link was Tim's own, and where the newer record's own link was typed by him: the file's question holds the home
  for x in select unnest(array['file', 'typed']) loop
    n := case x when 'file' then 77 else 78 end; insert into public.properties (address) values (n || ' Rbchip Street, Rbvale') returning id into fpid;
    r := public.agent_met_save(jsonb_build_object('how', 'Event', 'who', 'Neighbour', 'name', 'Rxeve' || x)); a1 := (r->>'contact_id')::uuid; insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got) values (a1, 'email', 'rxeve' || x || '@example.test', true, 'lead', 'given');
    insert into public.property_people (property_id, legal_name, email, role, position) values (fpid, 'Rxivy Rb' || x, 'rxeve' || x || '@example.test', 'owner', 1) returning id, contact_id into t2, a2; select id into lk from public.person_links where source = 'property_people' and source_id = t2;
    update public.crm_property_links set source = 'relab_tim' where contact_id = a2 and property_id = fpid and x = 'typed'; perform public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxivy Rb' || x, 'property_id', fpid));
    perform public.agent_contact_owns(a1, jsonb_build_object('address', n || ' Rbchip Street, Rbvale')); perform public.agent_contact_owns(a1, jsonb_build_object('address', n || ' Rbchip Street, Rbvale', 'current', false)); j := public.agent_person_link_resolve(lk, true);
    if coalesce((a1 <> a2 and (select is_current from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner') and (select count(*) = 2 from public.crm_contact_changes where contact_id = a1 and what = 'owns_add') and not exists (select 1 from public.crm_contact_changes where contact_id = a1 and what = 'owns_add' and public.contact_change_can_undo(id)) and j->'said'->'ended_since' = '[]'::jsonb), false) then out := out || 't4 a file''s question at a home he had ended: the file''s word, and no undo that would end it; '; good := good + 1; else bad := bad + 1; out := out || 'T4 A FILE''S QUESTION AT A HOME HE HAD ENDED: THE FILE''S WORD, AND NO UNDO THAT WOULD END IT IS WRONG; '; end if;
  end loop;

  -- ── T2. a no to emails, when only the record he already had was met ──
  for x in select unnest(array['said no', 'do not contact', 'address', 'nobody met', 'nothing said']) loop
    n := (case x when 'said no' then 20 when 'do not contact' then 21 when 'address' then 22 when 'nobody met' then 23 else 24 end);
    if x = 'nobody met' then j2 := public.agent_lead_create(jsonb_build_object('kind', 'seller', 'place', 'Rbvale', 'name', 'Rxno' || n, 'phone', '021 000 08' || n)); a1 := (j2->'person'->>'contact_id')::uuid;
    else r := public.agent_met_save(jsonb_build_object('how', 'Event', 'who', 'Just met', 'name', 'Rxno' || n, 'phone', '021 000 08' || n)); a1 := (r->>'contact_id')::uuid; end if;
    perform public.agent_contact_save(a1, '{"consent":{"state":"opted_in","how":"Rb asked"}}'); insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got) values (a1, 'email', 'rxno' || n || '@example.test', true, 'lead', 'given');
    j2 := public.agent_lead_create(jsonb_build_object('kind', 'seller', 'place', 'Rbvale', 'source', 'letter', 'name', 'Rxno' || n, 'phone', '021 000 08' || n)); a2 := (j2->'person'->>'contact_id')::uuid; select id into lk from public.person_links where source = 'lead' and source_id = (j2->>'id')::uuid;
    insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got, opted_out_at) values (a2, 'email', 'rxno' || n || '@example.test', true, 'lead', 'given', case when x = 'address' then now() - interval '3 days' end);
    if x in ('said no', 'nobody met') then perform public.agent_contact_save(a2, '{"consent":{"state":"opted_out","how":"Rb told you no"}}'); elsif x = 'do not contact' then update public.crm_contacts set status = 'do_not_contact' where id = a2; end if;
    j := public.agent_person_link_resolve(lk, true);
    if x = 'nothing said' then
      if coalesce((a1 <> a2 and (select marketing_consent = 'opted_in' and status <> 'do_not_contact' from public.crm_contacts where id = a1) and not (j ? 'said')), false) then out := out || 't2 nothing to carry: their yes stands, and nothing is said; '; good := good + 1; else bad := bad + 1; out := out || 'T2 NOTHING TO CARRY: THEIR YES STANDS, AND NOTHING IS SAID IS WRONG; '; end if;
    else
      if coalesce((a1 <> a2 and (select marketing_consent = 'opted_out' and (x <> 'do not contact' or status = 'do_not_contact') from public.crm_contacts where id = a1) and (j->'said'->>'emails_no')::boolean and (select archived_at is not null from public.crm_contacts where id = a2) and (x <> 'address' or (select opted_out_at is not null from public.crm_contact_methods where contact_id = a1 and kind = 'email'))), false) then out := out || 't2 only the kept record was met, or neither was (083): said no, do not contact, or opted out at an address, each turns their yes into a no; '; good := good + 1; else bad := bad + 1; out := out || 'T2 ONLY THE KEPT RECORD WAS MET, OR NEITHER WAS (083): SAID NO, DO NOT CONTACT, OR OPTED OUT AT AN ADDRESS, EACH TURNS THEIR YES INTO A NO IS WRONG; '; end if;
    end if;
  end loop;
  -- a file's question about someone never met, and a kept record he has archived: the no is never lost there either
  insert into public.properties (address) values ('79 Rbchip Street, Rbvale') returning id into fpid;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rxfred"}'); a1 := (r->>'contact_id')::uuid; insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got) values (a1, 'email', 'rxfred@example.test', true, 'lead', 'given'); perform public.agent_contact_save(a1, '{"consent":{"state":"opted_in","how":"Rb asked"}}');
  insert into public.property_people (property_id, legal_name, email, role, position) values (fpid, 'Rxgail Rbone', 'rxfred@example.test', 'owner', 1) returning id, contact_id into t1, a2; select id into lk from public.person_links where source = 'property_people' and source_id = t1; update public.crm_contacts set status = 'do_not_contact', how_met = 'letter' where id = a2; update public.crm_contacts set how_met = null, met_on = null, how_met_note = null where id = a1;
  j := public.agent_person_link_resolve(lk, true);
  if coalesce((a1 <> a2 and (select marketing_consent = 'opted_out' and status = 'do_not_contact' and how_met is null from public.crm_contacts where id = a1) and j->'said' = '{"emails_no":true}'::jsonb and (select contact_id = a1 from public.property_people where id = t1)), false) then out := out || 't2 a file''s question: only the no comes across, and it is said; '; good := good + 1; else bad := bad + 1; out := out || 'T2 A FILE''S QUESTION: ONLY THE NO COMES ACROSS, AND IT IS SAID IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rxarch","phone":"021 000 0830"}'); a1 := (r->>'contact_id')::uuid; perform public.agent_contact_save(a1, '{"consent":{"state":"opted_in","how":"Rb asked"}}');
  j2 := public.agent_lead_create('{"kind":"seller","place":"Rbvale","name":"Rxarch","phone":"021 000 0830"}'); a2 := (j2->'person'->>'contact_id')::uuid; select id into lk from public.person_links where source = 'lead' and source_id = (j2->>'id')::uuid; perform public.agent_contact_save(a2, '{"consent":{"state":"opted_out","how":"Rb told you no"}}'); perform public.agent_person_archive(a1);
  j := public.agent_person_link_resolve(lk, true);
  if coalesce(((select marketing_consent = 'opted_out' and archived_at is not null from public.crm_contacts where id = a1) and (select contact_id = a1 from public.leads where id = (j2->>'id')::uuid) and exists (select 1 from public.crm_contact_changes where contact_id = a1 and what = 'consent' and label like 'Emails from you: Yes to No%')), false) then out := out || 't2 the kept one is archived: joined as today, and the no comes; '; good := good + 1; else bad := bad + 1; out := out || 'T2 THE KEPT ONE IS ARCHIVED: JOINED AS TODAY, AND THE NO COMES IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rxarc2","phone":"021 000 0831"}'); a1 := (r->>'contact_id')::uuid;
  j2 := public.agent_lead_create('{"kind":"seller","place":"Rbvale","name":"Rxarc2","phone":"021 000 0831"}'); a2 := (j2->'person'->>'contact_id')::uuid; select id into lk from public.person_links where source = 'lead' and source_id = (j2->>'id')::uuid; update public.crm_contacts set status = 'do_not_contact' where id = a2; perform public.agent_person_archive(a1);
  j := public.agent_person_link_resolve(lk, true); perform public.agent_person_restore(a1);
  if coalesce(((select marketing_consent = 'opted_out' and consent_source like '%: do not contact' and archived_at is null from public.crm_contacts where id = a1) and not (j ? 'said')), false) then out := out || 't2 the kept one was archived and never asked: do not contact is still a no once they are back; '; good := good + 1; else bad := bad + 1; out := out || 'T2 THE KEPT ONE WAS ARCHIVED AND NEVER ASKED: DO NOT CONTACT IS STILL A NO ONCE THEY ARE BACK IS WRONG; '; end if;

  -- ── U. beside the check for doubles (097) and the tiles (099) ──
  insert into public.properties (address, profile_only) values ('80 Rbchip Street, Rbvale', false) returning id into fpid;
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Ruone Rbdbl', 'phone', '021 000 0840', 'property_id', fpid, 'owns', true)); a1 := (r->>'contact_id')::uuid; perform public.agent_contact_save(a1, '{"consent":{"state":"opted_in","how":"Rb asked"}}');
  r := public.agent_met_save(jsonb_build_object('how', 'Event', 'who', 'Buyer', 'name', 'Ruone Rbdbl', 'phone', '021 000 0841', 'property_id', fpid, 'sit', jsonb_build_array('Call back'))); a2 := (r->>'contact_id')::uuid;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got) values (a2, 'email', 'ruone@example.test', true, 'lead', 'given'); insert into public.properties (address) values ('83 Rbchip Street, Rbvale') returning id into pid; insert into public.property_people (property_id, legal_name, email, role, position) values (pid, 'Ruone Rbdbl', 'ruone@example.test', 'owner', 1) returning id, contact_id into t1, c3; perform public.agent_contact_save(a2, '{"consent":{"state":"opted_out","how":"Rb told you no"}}');
  select count(*) into n from public.person_links where contact_id = a2; if coalesce((a1 <> a2 and n >= 2 and c3 = a2), false) then out := out || 'u1 two records of one person, the second on a file as well; '; good := good + 1; else bad := bad + 1; out := out || 'U1 TWO RECORDS OF ONE PERSON, THE SECOND ON A FILE AS WELL IS WRONG; '; end if;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  begin perform public.agent_person_link_resolve(lk, true); bad := bad + 1; out := out || 'U1 THE MEETING''S OWN QUESTION WAS ALLOWED; '; exception when others then if position('property file, so the two can' in sqlerrm) > 0 then out := out || 'u1 the meeting''s own question: refused; '; good := good + 1; else bad := bad + 1; out := out || 'U1 THE MEETING''S OWN QUESTION FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  j := public.agent_person_double_join(a1, a2, public.agent_double_get('person', a1, a2)->>'seen');
  if coalesce((j->>'state' = 'joined' and (select archived_at is not null and custom->>'joined_to' = a1::text from public.crm_contacts where id = a2)), false) then out := out || 'u1 the check for doubles joins them all the same; '; good := good + 1; else bad := bad + 1; out := out || 'U1 THE CHECK FOR DOUBLES JOINS THEM ALL THE SAME IS WRONG; '; end if;
  if coalesce((not exists (select 1 from public.person_links where contact_id = a2 or doubt_contact_id = a2 or (contact_id = a1 and doubt is not null)) and (select contact_id = a1 from public.property_people where id = t1) and (select contact_id = a1 from public.crm_communication_links where communication_id = (r->>'id')::uuid)), false) then out := out || 'u1 the meeting, the file and the question went with them; '; good := good + 1; else bad := bad + 1; out := out || 'U1 THE MEETING, THE FILE AND THE QUESTION WENT WITH THEM IS WRONG; '; end if;
  if coalesce(((select marketing_consent = 'opted_out' from public.crm_contacts where id = a1) and exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Call back')), false) then out := out || 'u1 the no and the chips too; '; good := good + 1; else bad := bad + 1; out := out || 'U1 THE NO AND THE CHIPS TOO IS WRONG; '; end if;
  if coalesce(((select is_current from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner') and public.agent_met_about(a1)->'lives' = '[]'::jsonb and not exists (select 1 from jsonb_array_elements(public.agent_met_tidy()) q where q->>'contact_id' = a2::text)), false) then out := out || 'u1 one owner there, never also living there; '; good := good + 1; else bad := bad + 1; out := out || 'U1 ONE OWNER THERE, NEVER ALSO LIVING THERE IS WRONG; '; end if;
  -- "Same person" from a meeting carries an interest in a home, and 099's picture rule is left to 099
  insert into public.properties (address, profile_only) values ('81 Rbchip Street, Rbvale', false) returning id into pid;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rutwo","phone":"021 000 0842"}'); a1 := (r->>'contact_id')::uuid; r := public.agent_met_save('{"how":"Open home","who":"Buyer","name":"Rutwo","phone":"021 000 0842"}'); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  if a2 <> a1 then perform public.agent_person_interest(a2, jsonb_build_object('how', 'open_home', 'property_id', pid)); perform public.agent_person_link_resolve(lk, true); end if;
  if coalesce((a1 <> a2 and exists (select 1 from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'open_home_attendee' and is_current) and (select archived_at is not null from public.crm_contacts where id = a2)), false) then out := out || 'u2 the open home they came to is on the one kept; '; good := good + 1; else bad := bad + 1; out := out || 'U2 THE OPEN HOME THEY CAME TO IS ON THE ONE KEPT IS WRONG; '; end if;
  -- on People's tiles: no name, so where or a number says who, and search finds them by it
  r := public.agent_met_save('{"how":"Event","who":"Just met","place":"Rbvale Flat"}'); r2 := public.agent_met_save('{"how":"Event","who":"Just met","phone":"021 000 0843"}');
  if coalesce(((select q->>'name' = '' and q->>'place' = 'Rbvale Flat' and q->>'how' = 'event' and q->>'find' like '%rbvale flat%' and q->>'find' like '%name not known%' from jsonb_array_elements(public.agent_people_cards()) q where q->>'id' = r->>'contact_id')), false) then out := out || 'u3 a tile with no name says the suburb, and is found by it; '; good := good + 1; else bad := bad + 1; out := out || 'U3 A TILE WITH NO NAME SAYS THE SUBURB, AND IS FOUND BY IT IS WRONG; '; end if;
  if coalesce(((select q->>'number' = '021 000 0843' and q->>'find' like '%0210000843%' from jsonb_array_elements(public.agent_people_cards()) q where q->>'id' = r2->>'contact_id')), false) then out := out || 'u3 and one with only a number, by that; '; good := good + 1; else bad := bad + 1; out := out || 'U3 AND ONE WITH ONLY A NUMBER, BY THAT IS WRONG; '; end if;
  if coalesce(((select not (q ? 'place') and not (q ? 'number') and q->>'find' not like '%name not known%' from jsonb_array_elements(public.agent_people_cards()) q where q->>'id' = a1::text)), false) then out := out || 'u3 anyone with a name: the tile is as 099 makes it; '; good := good + 1; else bad := bad + 1; out := out || 'U3 ANYONE WITH A NAME: THE TILE IS AS 099 MAKES IT IS WRONG; '; end if;
  -- a might sell met at the door is a lead whose source is door knocking, as his other leads are counted
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Ruthree","phone":"021 000 0844","address":"82 Rbchip Street, Rbvale"}');
  if coalesce(((select source = 'door_knocking' from public.leads where id = (r->>'lead_id')::uuid)), false) then out := out || 'u4 its lead came from door knocking; '; good := good + 1; else bad := bad + 1; out := out || 'U4 ITS LEAD CAME FROM DOOR KNOCKING IS WRONG; '; end if;

  -- ── V. review 4: what the join of the two jobs left ──
  insert into public.properties (address, profile_only) values ('84 Rbchip Street, Rbvale', false) returning id into pid;
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rvten Rbone', 'phone', '021 000 0845', 'property_id', pid)); a1 := (r->>'contact_id')::uuid;
  r2 := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Might sell', 'name', 'Rvsell Rbone', 'phone', '021 000 0848', 'property_id', pid)); a2 := (r2->>'contact_id')::uuid;
  r2 := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Just met', 'name', 'Rvowns Rbone', 'phone', '021 000 0849', 'property_id', pid, 'owns', true)); a3 := (r2->>'contact_id')::uuid;
  perform public.agent_property_shelve(pid, 'remove');
  if coalesce((exists (select 1 from jsonb_array_elements(public.agent_people_cards()) q where q->>'id' = a2::text)), false) then out := out || 'v1 and a might sell met there; '; good := good + 1; else bad := bad + 1; out := out || 'V1 AND A MIGHT SELL MET THERE IS WRONG; '; end if;
  perform public.agent_person_archive(a3); if coalesce(((select archived_at is not null from public.crm_contacts where id = a3)), false) then out := out || 'v1 an owner met there can be archived once the file is removed; '; good := good + 1; else bad := bad + 1; out := out || 'V1 AN OWNER MET THERE CAN BE ARCHIVED ONCE THE FILE IS REMOVED IS WRONG; '; end if;
  if coalesce((public.property_is_removed(pid) and exists (select 1 from jsonb_array_elements(public.agent_people_cards()) q where q->>'id' = a1::text) and exists (select 1 from jsonb_array_elements(public.agent_people()) q where q->>'id' = a1::text)), false) then out := out || 'v1 someone he met stays on people when the file at that address is removed; '; good := good + 1; else bad := bad + 1; out := out || 'V1 SOMEONE HE MET STAYS ON PEOPLE WHEN THE FILE AT THAT ADDRESS IS REMOVED IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvown Rbone","phone":"021 000 0846","address":"85 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  perform public.agent_contact_owns(a1, '{"address":"85 Rbchip Street, Rbvale"}');
  if coalesce(((select jsonb_array_length(q->'homes') = 1 and q->'homes'->0->>'role' = 'owner' from jsonb_array_elements(public.agent_people_cards()) q where q->>'id' = a1::text)), false) then out := out || 'v2 a home they live in and own is on the tile once; '; good := good + 1; else bad := bad + 1; out := out || 'V2 A HOME THEY LIVE IN AND OWN IS ON THE TILE ONCE IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Someone told me","who":"Might sell","name":"Rvtold","place":"Rbvale"}'); r2 := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Rvdoor","place":"Rbvale"}');
  if coalesce((public.lead_tile_json((r->>'lead_id')::uuid)->>'last_touch' is null and public.lead_tile_json((r2->>'lead_id')::uuid)->>'last_touch' is not null), false) then out := out || 'v3 only told about them: never in touch; at the door: in touch; '; good := good + 1; else bad := bad + 1; out := out || 'V3 ONLY TOLD ABOUT THEM: NEVER IN TOUCH; AT THE DOOR: IN TOUCH IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Event","who":"Just met","phone":"021 000 0847"}'); r2 := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvnum","phone":"021 000 0847"}');
  if coalesce((r2->>'doubt' = 'Same number as someone with no name, already on record. Check whether they are the same person.'), false) then out := out || 'v4 the question about someone with no name says so; '; good := good + 1; else bad := bad + 1; out := out || 'V4 THE QUESTION ABOUT SOMEONE WITH NO NAME SAYS SO IS WRONG; '; end if;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvnamed Q","phone":"021 000 0850"}'); r2 := public.agent_met_save('{"how":"Event","who":"Just met","phone":"021 000 0850"}');
  if coalesce((r2->>'doubt' = 'Same number as Rvnamed Q, already on record. Check whether they are the same person.'), false) then out := out || 'v4 and when it is the new one with no name; '; good := good + 1; else bad := bad + 1; out := out || 'V4 AND WHEN IT IS THE NEW ONE WITH NO NAME IS WRONG; '; end if;

  perform set_config('request.jwt.claims', '', true);
  if coalesce((md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = '760e3d102c39745128881f89f0bf8534'), false) then out := out || 'the signing guard unchanged; '; good := good + 1; else bad := bad + 1; out := out || 'THE SIGNING GUARD UNCHANGED IS WRONG; '; end if;
  raise exception 'ROLLBACK %', case when bad = 0 then 'all ' || good || ' checks passed' else 'PROBLEMS: ' || bad || ' of ' || (good + bad) end || E'\n' || out;
end $t$;
