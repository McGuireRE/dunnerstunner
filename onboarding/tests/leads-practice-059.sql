-- Rollback test for migration 059 (Leads pass 1). Run with onboarding/tests/leads-rollback.js, which puts the whole migration inside the
-- block, runs the checks and then raises, which undoes it all. Nothing is kept. The output is the exception message: values in lower
-- case; a line in CAPITALS means a value was wrong or something that should have been refused was allowed. The agent is simulated with
-- request.jwt.claims. Made-up names and addresses only ("Owner One", "12 Sample Place"); nothing sends email.
do $t$
declare out text := ''; r jsonb; r2 jsonb; x text; n int; m int; b boolean;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := json_build_object('email', 'owner.one@example.com', 'sub', '33333333-3333-3333-3333-333333333333', 'role', 'authenticated')::text;
  sig0 bigint; sigsha text; sig1 bigint; sigsha1 text; g0 text; g1 text; props0 bigint; c0 bigint; rel0 bigint;
  k bigint; qm0 text; rs0 text; qm1 text; rs1 text; vp uuid; vc uuid; vpl uuid; vq uuid; ca uuid; cb uuid; lnk uuid;
  vendor_claims text := json_build_object('email', 'given.one@example.com', 'sub', '44444444-4444-4444-4444-444444444444', 'role', 'authenticated')::text;
  found_claims text := json_build_object('email', 'found.one@example.com', 'sub', '55555555-5555-5555-5555-555555555555', 'role', 'authenticated')::text;
  found2_claims text := json_build_object('email', 'found.two@example.com', 'sub', '66666666-6666-6666-6666-666666666666', 'role', 'authenticated')::text;
  given2_claims text := json_build_object('email', 'given.two@example.com', 'sub', '77777777-7777-7777-7777-777777777777', 'role', 'authenticated')::text;
  plv_claims text := json_build_object('email', 'pl.vendor@example.com', 'sub', '88888888-8888-8888-8888-888888888888', 'role', 'authenticated')::text;
  l1 uuid; l2 uuid; l3 uuid; l4 uuid; l5 uuid; p1 uuid; p3 uuid; p4 uuid; p5 uuid; c1 uuid; c2 uuid; c3 uuid; fv uuid; lk uuid; t1 uuid; ow uuid; fid uuid;
begin
  select count(*), md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig0, sigsha from public.signatures;
  select md5(pg_get_functiondef('public.guard_signed_agreement()'::regprocedure)) into g0;
  select count(*) into props0 from public.properties; select count(*) into c0 from public.crm_contacts;
  -- the two existing functions 059 tightens, as they stand before (comment lines left out)
  select regexp_replace(prosrc, E'\\n[ ]*--[^\\n]*', '', 'g') into qm0 from pg_proc where oid = 'public.qa_mine(text,uuid,uuid)'::regprocedure;
  select regexp_replace(prosrc, E'\\n[ ]*--[^\\n]*', '', 'g') into rs0 from pg_proc where oid = 'public.agent_person_link_resolve(uuid,boolean)'::regprocedure;

  execute $mig$
alter table public.properties add column profile_only boolean not null default false;
comment on column public.properties.profile_only is 'A lead''s property (059): a profile, not a property file. Cleared by lead_becomes_file when work starts on it.';

create or replace function public.guard_profile_only() returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    if new.profile_only and coalesce(current_setting('app.lead_make', true), '') <> 'on' then raise exception 'Only a lead makes a property profile only'; end if;
  elsif new.profile_only and not old.profile_only then
    raise exception 'A property file can''t be made profile only';
  end if;
  return new;
end $$;
revoke all on function public.guard_profile_only() from public, anon, authenticated;
create trigger profile_only_guard before insert or update of profile_only on public.properties for each row execute function public.guard_profile_only();

create or replace function public.guard_shelf_profile_only() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.kind = 'property' and exists (select 1 from public.properties p where p.id = new.record_id and p.profile_only) then
    raise exception 'This is a lead''s property, not a property file, so it isn''t removed here';
  end if;
  return new;
end $$;
revoke all on function public.guard_shelf_profile_only() from public, anon, authenticated;
create trigger record_shelf_profile_only before insert on public.record_shelf for each row execute function public.guard_shelf_profile_only();

create table public.leads (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('seller', 'buyer')),
  status text not null default 'open' check (status in ('open', 'closed')),
  place text not null default '' check (length(place) <= 300),
  property_id uuid references public.properties(id) on delete restrict,
  contact_id uuid references public.crm_contacts(id) on delete set null,
  came_from text not null default '' check (length(came_from) <= 200),
  link text not null default '' check (length(link) <= 1000 and (link = '' or link ~* '^https?://')),
  told_by text not null default '' check (length(told_by) <= 200),
  told_by_contact_id uuid references public.crm_contacts(id) on delete set null,
  said text not null default '' check (length(said) <= 4000),
  notes text not null default '' check (length(notes) <= 20000),
  connected_at timestamptz,
  lockedon_added_at timestamptz,
  became_file_at timestamptz,
  closed_at timestamptz,
  closed_reason text check (closed_reason in ('sold_other', 'not_selling', 'no_reply', 'other')),
  closed_note text not null default '' check (length(closed_note) <= 1000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by text not null default coalesce(auth.jwt()->>'email', '') check (length(created_by) <= 254),
  check ((kind = 'seller') = (property_id is not null)),
  check ((status = 'closed') = (closed_at is not null)),
  check (status = 'closed' or closed_reason is null)
);
create index leads_property on public.leads (property_id);
create index leads_contact on public.leads (contact_id);
create trigger touch_leads before update on public.leads for each row execute function public.touch_updated();
alter table public.leads enable row level security;
create policy leads_agent_read on public.leads for select to authenticated using (public.is_agent());
revoke all on public.leads from anon;
revoke insert, update, delete, truncate, trigger, references on public.leads from authenticated;

alter table public.crm_contacts add column relationship text not null default 'contact' check (relationship in ('lead', 'contact', 'customer', 'client'));
alter table public.crm_contacts add column temperature text not null default 'dormant' check (temperature in ('dormant', 'warming', 'timeframe', 'in_transaction'));
alter table public.crm_contact_methods add column got text check (got in ('given', 'found'));
alter table public.crm_contact_methods add column found_where text check (length(found_where) <= 200);
alter table public.crm_contact_methods add column found_on date;

alter table public.person_links drop constraint person_links_source_check;
alter table public.person_links add constraint person_links_source_check check (source in ('property_people', 'agreement_people', 'prelisting', 'offer_signer',
  'lawyer_link', 'ql_listing', 'ql_seller_lead', 'lead'));

alter table public.crm_communications drop constraint crm_communications_channel_check;
alter table public.crm_communications add constraint crm_communications_channel_check check (channel = any (array['email', 'sms', 'call', 'meeting', 'note',
  'letter', 'open_home', 'other', 'door_knock', 'direct_message', 'sighting']));
alter table public.crm_communication_links add column lead_id uuid references public.leads(id) on delete set null;
create index crm_cl_lead_idx on public.crm_communication_links (lead_id);

alter table public.crm_tasks add column lead_id uuid references public.leads(id) on delete cascade;
create unique index crm_tasks_one_open_per_lead on public.crm_tasks (lead_id) where done_at is null and lead_id is not null;

insert into public.repo_kinds (kind, folder, position, shareable, exportable) values ('Post or listing screenshot', 'agency', 217, false, false);
alter table public.property_notes add column lead_id uuid references public.leads(id) on delete set null;

create or replace function public.lead_becomes_file() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.property_id is not null then
    update public.properties set profile_only = false where id = new.property_id and profile_only;
    update public.leads set became_file_at = now() where property_id = new.property_id and became_file_at is null and status = 'open';
  end if;
  return null;
end $$;
revoke all on function public.lead_becomes_file() from public, anon, authenticated;
create trigger lead_becomes_file after insert on public.first_visits for each row execute function public.lead_becomes_file();
create trigger lead_becomes_file after insert on public.property_inspections for each row execute function public.lead_becomes_file();
create trigger lead_becomes_file after insert on public.appraisal_views for each row execute function public.lead_becomes_file();
create trigger lead_becomes_file after insert on public.agreements for each row execute function public.lead_becomes_file();
create trigger lead_becomes_file after insert on public.prelistings for each row execute function public.lead_becomes_file();

create or replace function public.lead_text(p jsonb, k text, n int) returns text language plpgsql immutable set search_path = public as $$
declare v text := btrim(regexp_replace(coalesce(p->>k, ''), '[[:cntrl:]]', ' ', 'g'));
begin
  if length(v) > n then raise exception 'That is too long (% characters at most)', n; end if;
  return v;
end $$;
create or replace function public.lead_addr(t text) returns text language sql immutable set search_path = public as $$
  select btrim(regexp_replace(coalesce(t, ''), '\s+', ' ', 'g'));
$$;
create or replace function public.lead_property_for(p_address text, out property_id uuid, out made boolean) language plpgsql security definer set search_path = public as $$
declare a text := public.lead_addr(p_address);
begin
  made := false;
  if length(a) > 300 then raise exception 'That address is too long'; end if;
  if length(a) >= 3 then
    perform pg_advisory_xact_lock(hashtext('lw1-address:' || lower(a)));
    select p.id into property_id from public.properties p where lower(public.lead_addr(p.address)) = lower(a) order by p.created_at limit 1;
    if property_id is not null then return; end if;
  end if;
  perform set_config('app.lead_make', 'on', true);
  insert into public.properties (address, profile_only) values (case when length(a) >= 3 then a else '' end, true) returning id into property_id;
  perform set_config('app.lead_make', 'off', true);
  made := true;
end $$;
create or replace function public.lead_method(p_contact uuid, p_kind text, p_value text, p_label text, p_got text, p_where text, p_on date) returns uuid
language plpgsql security definer set search_path = public as $$
declare v text := btrim(coalesce(p_value, '')); mid uuid; k text := p_kind;
begin
  if v = '' then return null; end if;
  if k = 'phone' and public.crm_norm_value('mobile', v) like '02%' then k := 'mobile'; end if;
  if k not in ('email', 'mobile', 'phone', 'address', 'website', 'social') then raise exception 'Choose what kind of contact it is'; end if;
  if coalesce(p_got, '') not in ('given', 'found') then raise exception 'Say whether it was given or found'; end if;
  if length(v) > 300 or length(coalesce(p_label, '')) > 60 or length(coalesce(p_where, '')) > 200 then raise exception 'That is too long'; end if;
  if k = 'email' then v := lower(v); if v !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Check the email address'; end if; end if;
  insert into public.crm_contact_methods as m (contact_id, kind, label, value, is_primary, source, got, found_where, found_on)
  values (p_contact, k, nullif(btrim(coalesce(p_label, '')), ''), v,
          not exists (select 1 from public.crm_contact_methods x where x.contact_id = p_contact and (x.kind = k or (k in ('mobile', 'phone') and x.kind in ('mobile', 'phone')))),
          'lead', p_got, case when p_got = 'found' then nullif(btrim(coalesce(p_where, '')), '') end, case when p_got = 'found' then coalesce(p_on, current_date) end)
  on conflict (contact_id, kind, value_norm) do update set
    got = case when m.got is null and excluded.got = 'given' then 'given' else m.got end,
    label = coalesce(m.label, excluded.label),
    found_where = case when m.got = 'found' then coalesce(m.found_where, excluded.found_where) else m.found_where end,
    found_on = case when m.got = 'found' then coalesce(m.found_on, excluded.found_on) else m.found_on end
  returning id into mid;
  return mid;
end $$;
revoke all on function public.lead_text(jsonb, text, int), public.lead_addr(text), public.lead_property_for(text),
  public.lead_method(uuid, text, text, text, text, text, date) from public, anon, authenticated;

create or replace function public.agent_lead_create(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare k text := coalesce(p->>'kind', ''); pl text; ad text; pid uuid; lid uuid; matched boolean := false; made boolean := false; person jsonb := null;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  if k not in ('seller', 'buyer') then raise exception 'Choose seller or buyer'; end if;
  pl := public.lead_text(p, 'place', 300); ad := public.lead_addr(p->>'address');
  if pl = '' and ad = '' and nullif(p->>'property_id', '') is null and public.lead_text(p, 'notes', 20000) = '' and public.lead_text(p, 'said', 4000) = ''
     and public.lead_text(p, 'link', 1000) = '' and coalesce(btrim(p->>'name'), '') = '' and coalesce(btrim(p->>'email'), '') = '' and coalesce(btrim(p->>'phone'), '') = ''
     and coalesce(btrim(p->>'social'), '') = '' then
    raise exception 'Add a place, a name, a link or a line of notes';
  end if;
  if k = 'seller' then
    if nullif(p->>'property_id', '') is not null then
      begin pid := (p->>'property_id')::uuid; exception when others then raise exception 'Property not found'; end;
      if not exists (select 1 from public.properties where id = pid) then raise exception 'Property not found'; end if;
      if public.property_is_removed(pid) then raise exception 'This property file is in Removed. Bring it back first'; end if;
      matched := true;
    else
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
  if pid is not null and not (select profile_only from public.properties where id = pid) then update public.leads set became_file_at = now() where id = lid; end if;
  if coalesce(btrim(p->>'name'), '') <> '' or coalesce(btrim(p->>'email'), '') <> '' or coalesce(btrim(p->>'phone'), '') <> '' or coalesce(btrim(p->>'social'), '') <> '' then
    person := public.agent_lead_person(lid, jsonb_build_object('as', 'main', 'name', p->>'name', 'email', p->>'email', 'email_got', coalesce(p->>'email_got', 'given'),
      'email_where', p->>'email_where', 'phone', p->>'phone', 'phone_got', coalesce(p->>'phone_got', 'given'), 'phone_where', p->>'phone_where',
      'social', p->>'social', 'social_label', p->>'social_label', 'social_got', coalesce(p->>'social_got', p->>'email_got', 'given'), 'social_where', coalesce(p->>'social_where', p->>'email_where')));
  end if;
  return jsonb_build_object('id', lid, 'property_id', pid, 'matched', matched, 'made', made, 'person', person,
    'file', pid is not null and not coalesce((select profile_only from public.properties where id = pid), false));
end $$;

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
      if other.id is not null then raise exception 'That address is already on record as "%". Close this lead and capture it again from that address, so the place keeps one record', other.address; end if;
    end if;
    k0 := public.sales_prop_key(pr.address); k1 := public.sales_prop_key(a);
    update public.properties set address = a where id = pr.id;
    if k0 is not null and k1 is not null and k0 <> k1 then update public.property_notes set prop_key = k1, updated_at = now() where lead_id = l.id and prop_key = k0; end if;
    if (select place from public.leads where id = l.id) = '' then update public.leads set place = left(a, 300) where id = l.id; end if;
  end if;
  return (select to_jsonb(x) from public.leads x where x.id = l.id);
end $$;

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
      insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', '', 'lead', 'unknown', 'lead') returning id into cid;
      mb := 'new';
    else
      select x.contact_id, x.matched_by, x.doubt, x.doubt_contact into cid, mb, dbt, dc
        from public.person_find(nm, null, em, l.property_id, true, 'lead') x;
      if cid is null then raise exception 'Add a name or an email'; end if;
      if mb = 'new' then update public.crm_contacts set relationship = 'lead', display_name = case when nm = '' then '' else display_name end where id = cid; end if;
    end if;
  end if;
  fnd := array(select x.id from public.crm_contact_methods x where x.contact_id = cid and x.got = 'found');
  if em <> '' then kf := public.lead_method(cid, 'email', em, null, coalesce(p->>'email_got', 'given'), p->>'email_where', null) = any(fnd); end if;
  if ph <> '' then kf := public.lead_method(cid, 'phone', ph, null, coalesce(p->>'phone_got', 'given'), p->>'phone_where', null) = any(fnd) or kf; end if;
  if so <> '' then kf := public.lead_method(cid, 'social', so, p->>'social_label', coalesce(p->>'social_got', 'given'), p->>'social_where', null) = any(fnd) or kf; end if;
  if a = 'main' then
    if l.contact_id is not null and l.contact_id <> cid and l.property_id is not null then
      update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date)
       where contact_id = l.contact_id and property_id = l.property_id and role = 'owner' and source = 'lead';
    end if;
    update public.leads set contact_id = cid where id = l.id;
    insert into public.person_links as x (contact_id, source, source_id, property_id, role, matched_by, doubt, doubt_contact_id)
    values (cid, 'lead', l.id, l.property_id, case when l.property_id is not null and coalesce((p->>'owner')::boolean, true) then 'owner' end, mb, dbt, dc)
    on conflict (source, source_id) do update set contact_id = excluded.contact_id, property_id = excluded.property_id, role = excluded.role,
      matched_by = excluded.matched_by, doubt = excluded.doubt, doubt_contact_id = excluded.doubt_contact_id, resolved_at = null, resolved_by = null, updated_at = now();
  end if;
  if (a = 'main' and l.property_id is not null and coalesce((p->>'owner')::boolean, true)) or a = 'owner' then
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

create or replace function public.agent_contact_save(p_contact uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.crm_contacts; w jsonb := p->'want'; t text; pid uuid; sub text[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into c from public.crm_contacts where id = p_contact for update;
  if c.id is null or c.archived_at is not null then raise exception 'Person not found'; end if;
  if jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  if p ? 'name' and public.lead_text(p, 'name', 200) = '' then raise exception 'Add their name'; end if;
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

create or replace function public.agent_contact_method(p_contact uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare mid uuid; m public.crm_contact_methods; kf boolean; fnd uuid[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not exists (select 1 from public.crm_contacts where id = p_contact and archived_at is null) then raise exception 'Person not found'; end if;
  if coalesce((p->>'given_now')::boolean, false) then
    begin mid := (p->>'id')::uuid; exception when others then raise exception 'Not found'; end;
    update public.crm_contact_methods set got = 'given' where id = mid and contact_id = p_contact and got = 'found' returning * into m;
    if m.id is null then raise exception 'Only a found way to reach them can be marked given'; end if;
    return to_jsonb(m);
  end if;
  if coalesce((p->>'remove')::boolean, false) then
    begin mid := (p->>'id')::uuid; exception when others then raise exception 'Not found'; end;
    select * into m from public.crm_contact_methods where id = mid and contact_id = p_contact;
    if m.id is null then raise exception 'Not found'; end if;
    if coalesce(m.source, '') not in ('lead', 'tim') then raise exception 'This came from a property file or a form, so it stays'; end if;
    delete from public.crm_contact_methods where id = m.id;
    return jsonb_build_object('removed', m.id);
  end if;
  fnd := array(select x.id from public.crm_contact_methods x where x.contact_id = p_contact and x.got = 'found');
  mid := public.lead_method(p_contact, coalesce(p->>'kind', ''), p->>'value', p->>'label', p->>'got', p->>'where',
    case when coalesce(p->>'on', '') ~ '^\d{4}-\d{2}-\d{2}$' then (p->>'on')::date end);
  if mid is null then raise exception 'Type it first'; end if;
  kf := mid = any(fnd);
  return (select to_jsonb(x) || jsonb_build_object('kept_found', coalesce(kf, false)) from public.crm_contact_methods x where x.id = mid);
end $$;

create or replace function public.agent_contact_owns(p_contact uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare pid uuid; x public.crm_property_links; cur boolean := coalesce((p->>'current')::boolean, true); s date; e date; lk uuid;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not exists (select 1 from public.crm_contacts where id = p_contact and archived_at is null) then raise exception 'Person not found'; end if;
  if coalesce((p->>'remove')::boolean, false) then
    begin lk := (p->>'id')::uuid; exception when others then raise exception 'Not found'; end;
    select * into x from public.crm_property_links where id = lk and contact_id = p_contact;
    if x.id is null then raise exception 'Not found'; end if;
    if x.source is distinct from 'relab_tim' then raise exception 'This link came from a property file or a lead, so it stays'; end if;
    delete from public.crm_property_links where id = x.id;
    return jsonb_build_object('removed', x.id);
  end if;
  if length(public.lead_addr(p->>'address')) < 3 then raise exception 'Add the address'; end if;
  if coalesce(p->>'started_on', '') ~ '^\d{4}-\d{2}-\d{2}$' then s := (p->>'started_on')::date; end if;
  if coalesce(p->>'ended_on', '') ~ '^\d{4}-\d{2}-\d{2}$' then e := (p->>'ended_on')::date; end if;
  if s is not null and e is not null and e < s then raise exception 'The end comes before the start'; end if;
  select q.property_id into pid from public.lead_property_for(p->>'address') q;
  if public.property_is_removed(pid) then raise exception 'That address is a property file in Removed'; end if;
  insert into public.crm_property_links as y (contact_id, property_id, role, is_current, started_on, ended_on, notes, source)
  values (p_contact, pid, 'owner', cur and e is null, s, case when cur and e is null then null else coalesce(e, current_date) end,
          nullif(public.lead_text(p, 'notes', 1000), ''), 'relab_tim')
  on conflict (contact_id, property_id, role) do update set
    is_current = case when y.source = 'relab_tim' then excluded.is_current else y.is_current end,
    started_on = case when y.source = 'relab_tim' then excluded.started_on else y.started_on end,
    ended_on = case when y.source = 'relab_tim' then excluded.ended_on else y.ended_on end,
    notes = case when y.source = 'relab_tim' then excluded.notes else coalesce(y.notes, excluded.notes) end
  returning id into lk;
  return (select to_jsonb(z) from public.crm_property_links z where z.id = lk);
end $$;

create or replace function public.agent_lead_touch(p_id uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare l public.leads; ch text := coalesce(p->>'channel', ''); at timestamptz := now(); cid uuid;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id;
  if l.id is null then raise exception 'Lead not found'; end if;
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

create or replace function public.agent_lead_step(p_id uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare l public.leads; t public.crm_tasks; ti text := public.lead_text(p, 'title', 200); due timestamptz;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id for update;
  if l.id is null then raise exception 'Lead not found'; end if;
  select * into t from public.crm_tasks where lead_id = l.id and done_at is null for update;
  if coalesce((p->>'done')::boolean, false) then
    if t.id is null then raise exception 'There is no next step to tick off'; end if;
    update public.crm_tasks set done_at = now() where id = t.id;
    t.id := null;
  end if;
  if ti <> '' then
    if coalesce(p->>'due_on', '') !~ '^\d{4}-\d{2}-\d{2}$' then raise exception 'Choose the day'; end if;
    due := ((p->>'due_on')::date + time '09:00') at time zone 'Pacific/Auckland';
    if t.id is not null then update public.crm_tasks set title = ti, due_at = due where id = t.id;
    else insert into public.crm_tasks (title, due_at, contact_id, property_id, source, lead_id) values (ti, due, l.contact_id, l.property_id, 'lead', l.id); end if;
  end if;
  return (select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc), '[]'::jsonb) from public.crm_tasks x where x.lead_id = l.id);
end $$;

create or replace function public.agent_lead_close(p_id uuid, p_reason text, p_note text) returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p_reason, '') not in ('sold_other', 'not_selling', 'no_reply', 'other') then raise exception 'Choose why'; end if;
  if length(coalesce(p_note, '')) > 1000 then raise exception 'That note is too long'; end if;
  update public.leads set status = 'closed', closed_at = now(), closed_reason = p_reason, closed_note = btrim(coalesce(p_note, '')) where id = p_id and status = 'open';
  if not found then raise exception 'Lead not found, or already closed'; end if;
  return (select to_jsonb(x) from public.leads x where x.id = p_id);
end $$;
create or replace function public.agent_lead_reopen(p_id uuid) returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.leads set status = 'open', closed_at = null, closed_reason = null, closed_note = '' where id = p_id and status = 'closed';
  if not found then raise exception 'Lead not found, or not closed'; end if;
  return (select to_jsonb(x) from public.leads x where x.id = p_id);
end $$;

create or replace function public.agent_lead_connect(p_id uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare l public.leads;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id for update;
  if l.id is null then raise exception 'Lead not found'; end if;
  if l.contact_id is null then raise exception 'Add the person you connected with first'; end if;
  update public.leads set connected_at = coalesce(connected_at, now()) where id = l.id;
  update public.crm_contacts set relationship = 'contact', temperature = 'dormant'
   where relationship = 'lead' and (id = l.contact_id or (l.property_id is not null and id in
     (select x.contact_id from public.crm_property_links x where x.property_id = l.property_id and x.role = 'owner' and x.is_current and x.source = 'lead')));
  return (select to_jsonb(x) from public.leads x where x.id = l.id);
end $$;
create or replace function public.agent_lead_lockedon(p_id uuid, p_on boolean) returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.leads set lockedon_added_at = case when p_on then coalesce(lockedon_added_at, now()) end where id = p_id;
  if not found then raise exception 'Lead not found'; end if;
  return (select to_jsonb(x) from public.leads x where x.id = p_id);
end $$;

create or replace function public.agent_lead_council(p_id uuid, p_lookup uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare l public.leads; pr public.properties; lk public.council_lookups; it jsonb; k text; pk text; v jsonb; n int := 0;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id;
  if l.id is null or l.property_id is null then raise exception 'Lead not found'; end if;
  select * into pr from public.properties where id = l.property_id;
  if not pr.profile_only then return jsonb_build_object('recorded', 0, 'file', true); end if;
  select * into lk from public.council_lookups where id = p_lookup;
  if lk.id is null then raise exception 'Lookup not found'; end if;
  if lk.property_id is not null and lk.property_id <> pr.id then raise exception 'That lookup is for another property'; end if;
  if lk.status <> 'ok' then return jsonb_build_object('recorded', 0); end if;
  if lk.created_at < now() - interval '30 days' then raise exception 'That lookup is more than 30 days old. Look again first'; end if;
  if not public.council_lookup_fits(pr.address, lk) then raise exception 'That lookup is for another address'; end if;
  for it in select x from jsonb_array_elements(coalesce(lk.result->'values', '[]'::jsonb)) x loop
    k := it->>'key';
    if k is null or k !~ '^[a-z0-9_]{1,60}$' or coalesce(jsonb_typeof(it->'value'), '') not in ('string', 'number') or btrim(it->>'value') = '' then continue; end if;
    pk := case k when 'land_area' then 'pLand' else k end;
    if pk = 'pLand' then
      if btrim(it->>'value') !~ '^[0-9]+(\.[0-9]+)?$' then continue; end if;
      v := to_jsonb(round(btrim(it->>'value')::numeric));
    else v := it->'value'; end if;
    perform public.profile_record(pr.id, pk, v, 'council', null, coalesce(it->>'as_of_label', it->>'as_of', left(it->>'fetched_at', 10)), it->>'source_name',
      it->>'display', it->>'label', coalesce(auth.jwt()->>'email', 'agent'), 'never');
    n := n + 1;
  end loop;
  update public.council_lookups set property_id = pr.id where id = lk.id and property_id is null;
  return jsonb_build_object('recorded', n);
end $$;

create or replace function public.agent_lead_note(p_id uuid, p_body text) returns jsonb language plpgsql security definer set search_path = public as $$
declare l public.leads; k text; n public.property_notes;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id;
  if l.id is null then raise exception 'Lead not found'; end if;
  if length(btrim(coalesce(p_body, ''))) = 0 then raise exception 'Write the note first'; end if;
  if length(p_body) > 4000 then raise exception 'That note is too long'; end if;
  if exists (select 1 from public.properties where id = l.property_id and not profile_only) then raise exception 'This place is a property file now. Add notes on the property file'; end if;
  k := public.sales_prop_key((select address from public.properties where id = l.property_id));
  if k is null then raise exception 'Add the street address first. Until then, keep notes in the lead''s own notes'; end if;
  insert into public.property_notes (prop_key, body, audience, created_by, lead_id) values (k, btrim(p_body), 'private', left(coalesce(auth.jwt()->>'email', 'agent'), 254), l.id) returning * into n;
  return jsonb_build_object('id', n.id, 'body', n.body, 'created_at', n.created_at);
end $$;

create or replace function public.lead_person_json(p_contact uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', c.id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'legal_name', c.legal_name, 'preferred_name', c.preferred_name, 'relationship', c.relationship,
    'temperature', c.temperature, 'notes', c.notes, 'last_contacted_at', c.last_contacted_at, 'marketing_consent', c.marketing_consent,
    'methods', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'kind', m.kind, 'label', m.label, 'value', m.value, 'got', m.got, 'found_where', m.found_where,
        'found_on', m.found_on, 'source', m.source, 'opted_out', m.opted_out_at is not null) order by m.kind, m.created_at), '[]'::jsonb) from public.crm_contact_methods m where m.contact_id = c.id))
  from public.crm_contacts c where c.id = p_contact;
$$;
create or replace function public.agent_leads() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'status', l.status, 'place', l.place, 'property_id', l.property_id,
      'address', p.address, 'profile_only', p.profile_only, 'contact_id', l.contact_id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'connected_at', l.connected_at,
      'lockedon_added_at', l.lockedon_added_at, 'became_file_at', l.became_file_at, 'closed_at', l.closed_at, 'closed_reason', l.closed_reason,
      'created_at', l.created_at, 'updated_at', l.updated_at,
      'step', (select jsonb_build_object('id', t.id, 'title', t.title, 'due_at', t.due_at) from public.crm_tasks t where t.lead_id = l.id and t.done_at is null))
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
        from public.crm_relationships r where r.from_contact_id = l.contact_id),
    'touches', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'channel', m.channel, 'direction', m.direction, 'occurred_at', m.occurred_at, 'summary', m.summary) order by m.occurred_at desc), '[]'::jsonb)
        from public.crm_communications m where exists (select 1 from public.crm_communication_links x where x.communication_id = m.id and x.lead_id = l.id)),
    'steps', (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'title', t.title, 'due_at', t.due_at, 'done_at', t.done_at) order by t.done_at desc nulls first, t.created_at desc), '[]'::jsonb)
        from public.crm_tasks t where t.lead_id = l.id),
    'place_notes', (select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'body', n.body, 'created_at', n.created_at) order by n.created_at desc), '[]'::jsonb)
        from public.property_notes n where k is not null and n.prop_key = k and n.removed_at is null),
    'note_key', k);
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
       where c.id in (r.from_contact_id, r.to_contact_id)),
    'owns', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'property_id', x.property_id, 'address', p.address, 'profile_only', p.profile_only, 'role', x.role,
        'is_current', x.is_current, 'started_on', x.started_on, 'ended_on', x.ended_on, 'notes', x.notes, 'source', x.source, 'created_at', x.created_at,
        'removed', public.property_is_removed(p.id), 'lead_id', (select l.id from public.leads l where l.property_id = p.id order by l.created_at desc limit 1))
        order by x.is_current desc, x.created_at), '[]'::jsonb)
        from public.crm_property_links x join public.properties p on p.id = x.property_id where x.contact_id = c.id and x.role = 'owner' and not public.property_is_removed(p.id)),
    'wants', (select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'type', w.profile_type, 'motivation', w.motivation, 'timeframe', w.timeframe, 'price_expectation', w.price_expectation,
        'price_min', w.price_min, 'price_max', w.price_max, 'suburbs', w.suburbs, 'bedrooms_min', w.bedrooms_min, 'note', coalesce(w.criteria->>'note', w.notes), 'source', w.source)
        order by w.profile_type), '[]'::jsonb) from public.crm_profiles w where w.contact_id = c.id and w.status = 'active'),
    'touches', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'channel', m.channel, 'direction', m.direction, 'occurred_at', m.occurred_at, 'summary', m.summary) order by m.occurred_at desc), '[]'::jsonb)
        from public.crm_communications m where exists (select 1 from public.crm_communication_links x where x.communication_id = m.id and x.contact_id = c.id)),
    'leads', (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'place', l.place, 'status', l.status, 'connected_at', l.connected_at, 'became_file_at', l.became_file_at,
        'property_id', l.property_id) order by l.created_at desc), '[]'::jsonb) from public.leads l where l.contact_id = c.id or l.told_by_contact_id = c.id));
end $$;
create or replace function public.agent_people() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'legal_name', c.legal_name, 'preferred_name', c.preferred_name,
      'relationship', c.relationship, 'temperature', c.temperature) order by lower(c.display_name), c.id), '[]'::jsonb)
    from public.crm_contacts c
   where c.archived_at is null and c.relationship <> 'lead'
     and (c.lead_source = 'lead' or exists (select 1 from public.leads l where l.contact_id = c.id)
          or exists (select 1 from public.crm_property_links x where x.contact_id = c.id and x.source = 'lead'))
     and not (exists (select 1 from public.person_links x where x.contact_id = c.id)
              and not exists (select 1 from public.person_links x where x.contact_id = c.id and (x.property_id is null or not public.property_is_removed(x.property_id)))));
end $$;
create or replace function public.agent_lead_people_for(p_property uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('contact_id', c.id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''),
      'email', (select m.value from public.crm_contact_methods m where m.contact_id = c.id and m.kind = 'email' and m.got is distinct from 'found' and m.opted_out_at is null order by m.is_primary desc, m.created_at limit 1),
      'phone', (select m.value from public.crm_contact_methods m where m.contact_id = c.id and m.kind in ('mobile', 'phone') order by m.is_primary desc, m.created_at limit 1),
      'lead_id', q.lead_id) order by q.first), '[]'::jsonb)
    from (select x.contact_id, min(l.id::text)::uuid lead_id, min(x.created_at) first from public.leads l
            join public.crm_property_links x on x.property_id = l.property_id and x.role = 'owner' and x.is_current and x.source = 'lead'
           where l.property_id = p_property and l.status = 'open' group by x.contact_id) q
    join public.crm_contacts c on c.id = q.contact_id where c.archived_at is null);
end $$;

create or replace function public.agent_lead_met(p_property uuid, p_contact uuid) returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.crm_contacts set relationship = 'contact', temperature = 'dormant'
   where id = p_contact and relationship = 'lead'
     and exists (select 1 from public.leads l join public.crm_property_links x on x.property_id = l.property_id and x.contact_id = p_contact and x.role = 'owner' and x.is_current and x.source = 'lead'
                  where l.property_id = p_property and l.status = 'open');
  return jsonb_build_object('contact', found);
end $$;

CREATE OR REPLACE FUNCTION public.qa_mine(p_source text, p_ref uuid, p_contact uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select auth.uid() is not null and (
    (p_source = 'questionnaire' and exists (select 1 from public.prelistings pl where pl.id = p_ref and pl.status <> 'closed'
        and (pl.user_id = auth.uid() or lower(pl.contact_email) = lower(coalesce(auth.jwt()->>'email', '')))))
    or (p_contact is not null and coalesce(auth.jwt()->>'email', '') <> '' and exists (select 1 from public.crm_contact_methods m
        where m.contact_id = p_contact and m.kind = 'email' and m.value_norm = lower(auth.jwt()->>'email') and m.got is distinct from 'found')));
$function$
;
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

revoke all on function public.agent_lead_create(jsonb), public.agent_lead_save(uuid, jsonb), public.agent_lead_person(uuid, jsonb),
  public.agent_contact_save(uuid, jsonb), public.agent_contact_method(uuid, jsonb), public.agent_contact_owns(uuid, jsonb),
  public.agent_lead_touch(uuid, jsonb), public.agent_lead_step(uuid, jsonb), public.agent_lead_close(uuid, text, text), public.agent_lead_reopen(uuid),
  public.agent_lead_connect(uuid), public.agent_lead_lockedon(uuid, boolean), public.agent_lead_council(uuid, uuid), public.agent_lead_note(uuid, text),
  public.agent_leads(), public.agent_lead_get(uuid), public.agent_person_get(uuid), public.agent_people(), public.agent_lead_people_for(uuid), public.agent_lead_met(uuid, uuid) from public, anon;
grant execute on function public.agent_lead_create(jsonb), public.agent_lead_save(uuid, jsonb), public.agent_lead_person(uuid, jsonb),
  public.agent_contact_save(uuid, jsonb), public.agent_contact_method(uuid, jsonb), public.agent_contact_owns(uuid, jsonb),
  public.agent_lead_touch(uuid, jsonb), public.agent_lead_step(uuid, jsonb), public.agent_lead_close(uuid, text, text), public.agent_lead_reopen(uuid),
  public.agent_lead_connect(uuid), public.agent_lead_lockedon(uuid, boolean), public.agent_lead_council(uuid, uuid), public.agent_lead_note(uuid, text),
  public.agent_leads(), public.agent_lead_get(uuid), public.agent_person_get(uuid), public.agent_people(), public.agent_lead_people_for(uuid), public.agent_lead_met(uuid, uuid) to authenticated;
revoke all on function public.lead_person_json(uuid) from public, anon, authenticated;
$mig$;

  -- each is now what the file says, and differs from before only by the one marked change
  select regexp_replace(prosrc, E'\\n[ ]*--[^\\n]*', '', 'g') into qm1 from pg_proc where oid = 'public.qa_mine(text,uuid,uuid)'::regprocedure;
  select regexp_replace(prosrc, E'\\n[ ]*--[^\\n]*', '', 'g') into rs1 from pg_proc where oid = 'public.agent_person_link_resolve(uuid,boolean)'::regprocedure;
  if md5(qm1) <> md5($b$
  select auth.uid() is not null and (
    (p_source = 'questionnaire' and exists (select 1 from public.prelistings pl where pl.id = p_ref and pl.status <> 'closed'
        and (pl.user_id = auth.uid() or lower(pl.contact_email) = lower(coalesce(auth.jwt()->>'email', '')))))
    or (p_contact is not null and coalesce(auth.jwt()->>'email', '') <> '' and exists (select 1 from public.crm_contact_methods m
        where m.contact_id = p_contact and m.kind = 'email' and m.value_norm = lower(auth.jwt()->>'email') and m.got is distinct from 'found')));
$b$) then out := out || 'QA_MINE IS NOT THE FILE''S; '; end if;
  if md5(rs1) <> md5($b$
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
end $b$) then out := out || 'AGENT_PERSON_LINK_RESOLVE IS NOT THE FILE''S; '; end if;
  if md5(replace(qm1, ' and m.got is distinct from ''found''', '')) <> md5(qm0) then out := out || 'QA_MINE CHANGED MORE THAN THE FOUND RULE; '; end if;
  if md5(replace(replace(rs1, ', source, got, found_where, found_on)', ', source)'), ', m.source, m.got, m.found_where, m.found_on from', ', m.source from')) <> md5(rs0) then out := out || 'AGENT_PERSON_LINK_RESOLVE CHANGED MORE THAN THE THREE COLUMNS; '; end if;
  out := out || 'qa_mine ' || left(md5(qm1), 8) || ', resolve ' || left(md5(rs1), 8) || '; ';

  perform set_config('request.jwt.claims', agent, true);
  -- applying it changes nothing anyone sees
  select count(*) into n from public.properties where profile_only;
  select count(*) into m from public.crm_contacts where relationship <> 'contact' or temperature <> 'dormant';
  out := out || 'after apply: ' || n || ' profile-only, ' || m || ' relabelled, ' || (select count(*) from public.leads) || ' leads; ';
  if n <> 0 or m <> 0 or (select count(*) from public.leads) <> 0 or (select count(*) from public.properties) <> props0 then out := out || 'APPLYING IT CHANGED A RECORD; '; end if;
  if (select count(*) from public.crm_contact_methods where got is not null) <> 0 then out := out || 'EXISTING METHODS MARKED; '; end if;
  if not exists (select 1 from public.repo_kinds where kind = 'Post or listing screenshot' and not shareable and not exportable) then out := out || 'SCREENSHOT KIND MISSING OR SHAREABLE; '; end if;

  -- ── quick capture: a seller with an address and a found email; nothing written that opens a vendor page ──
  r := public.agent_lead_create('{"kind":"seller","address":"12 Sample Place, Kenmure, Dunedin","notes":"Facebook post, wants to sell before winter","link":"https://example.com/post/1","name":"Owner One","email":"Owner.One@example.com","email_got":"found","email_where":"Facebook profile"}');
  l1 := (r->>'id')::uuid; p1 := (r->>'property_id')::uuid; c1 := (r->'person'->>'contact_id')::uuid;
  out := out || 'capture made=' || (r->>'made') || ' matched=' || (r->>'matched') || '; ';
  if not (select profile_only from public.properties where id = p1) or (r->>'made') <> 'true' then out := out || 'THE LEAD''S PROPERTY IS NOT PROFILE ONLY; '; end if;
  if (select relationship from public.crm_contacts where id = c1) <> 'lead' then out := out || 'A NEW PERSON ON A LEAD IS NOT A LEAD; '; end if;
  if (select got from public.crm_contact_methods where contact_id = c1 and kind = 'email') is distinct from 'found'
     or (select found_where from public.crm_contact_methods where contact_id = c1 and kind = 'email') is distinct from 'Facebook profile' then out := out || 'THE FOUND EMAIL IS NOT MARKED FOUND; '; end if;
  if exists (select 1 from public.property_people where property_id = p1) or exists (select 1 from public.prelistings where property_id = p1)
     or exists (select 1 from public.agreements where property_id = p1) then out := out || 'A LEAD WROTE AN ACCESS ROW; '; end if;
  if not exists (select 1 from public.person_links where source = 'lead' and source_id = l1 and contact_id = c1) then out := out || 'NO LEAD PERSON LINK; '; end if;
  if not exists (select 1 from public.crm_property_links where contact_id = c1 and property_id = p1 and role = 'owner' and is_current and source = 'lead') then out := out || 'NO OWNER LINK; '; end if;

  -- the person whose email it is signs in: they reach nothing
  perform set_config('request.jwt.claims', stranger, true);
  if public.is_property_party(p1) then out := out || 'THE FOUND EMAIL OPENS THE PROPERTY; '; end if;
  execute 'set local role authenticated';
  select count(*) into n from public.leads; select count(*) into m from public.properties where id = p1;
  execute 'reset role';
  out := out || 'stranger reads ' || n || ' leads, ' || m || ' of the property; ';
  if n <> 0 or m <> 0 then out := out || 'A VENDOR READ A LEAD; '; end if;
  begin perform public.agent_lead_create('{"kind":"seller","place":"Somewhere"}'); out := out || 'A STRANGER MADE A LEAD; '; exception when others then null; end;
  begin perform public.agent_leads(); out := out || 'A STRANGER LISTED LEADS; '; exception when others then null; end;
  begin perform public.agent_lead_get(l1); out := out || 'A STRANGER READ A LEAD; '; exception when others then null; end;
  begin perform public.my_property_profile(p1); r := public.my_property_profile(p1); if jsonb_array_length(coalesce(r->'facts', '[]')) > 0 then out := out || 'A STRANGER READ THE PROFILE; '; end if; exception when others then null; end;
  perform set_config('request.jwt.claims', agent, true);
  execute 'set local role authenticated';
  begin insert into public.leads (kind, place) values ('buyer', 'x'); out := out || 'TIM WROTE A LEAD DIRECTLY; '; exception when others then null; end;
  begin update public.properties set profile_only = true where id = (select id from public.properties where not profile_only order by created_at limit 1); if found then out := out || 'A FILE WAS MADE PROFILE ONLY; '; end if; exception when others then null; end;
  begin insert into public.properties (address, profile_only) values ('99 Hidden Way, Testville', true); out := out || 'A DIRECT INSERT MADE A PROFILE-ONLY PROPERTY; '; exception when others then null; end;
  execute 'reset role';

  -- privileges: closed to PUBLIC and anon
  for x in select p.oid::regprocedure::text from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and (p.proname like 'agent_lead%' or p.proname in ('agent_contact_save', 'agent_contact_method', 'agent_contact_owns', 'agent_person_get', 'agent_people', 'agent_leads')) loop
    if has_function_privilege('anon', x, 'execute') then out := out || 'ANON CAN RUN ' || upper(x) || '; '; end if;
    if not has_function_privilege('authenticated', x, 'execute') then out := out || 'TIM CAN''T RUN ' || upper(x) || '; '; end if;
  end loop;
  for x in select p.oid::regprocedure::text from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname in ('lead_property_for', 'lead_method', 'lead_person_json', 'lead_becomes_file', 'guard_profile_only', 'guard_shelf_profile_only') loop
    if has_function_privilege('authenticated', x, 'execute') then out := out || 'A HELPER IS OPEN: ' || upper(x) || '; '; end if;
  end loop;

  -- ── a second lead at the same address shares the record; a place-only lead has an empty address no matcher finds ──
  r := public.agent_lead_create('{"kind":"seller","address":"12  sample place, kenmure, dunedin","notes":"Neighbour mentioned it"}'); l2 := (r->>'id')::uuid;
  if (r->>'property_id')::uuid is distinct from p1 or (r->>'matched') <> 'true' then out := out || 'THE SAME ADDRESS MADE A SECOND RECORD; '; end if;
  r := public.agent_lead_create('{"kind":"seller","place":"Kenmure","notes":"Big hedge, for sale sign coming"}'); l3 := (r->>'id')::uuid; p3 := (r->>'property_id')::uuid;
  if (select address from public.properties where id = p3) <> '' or not (select profile_only from public.properties where id = p3) then out := out || 'A PLACE-ONLY LEAD HAS AN ADDRESS; '; end if;
  if public.appraisal_addr_same('', 'Kenmure') or public.appraisal_addr_same('', '1 Kenmure Road, Kenmure') then out := out || 'AN EMPTY ADDRESS MATCHES; '; end if;
  if public.sales_prop_key('') is not null then out := out || 'AN EMPTY ADDRESS HAS A KEY; '; end if;
  r := public.agent_inspection_start(null, 'Kenmure');
  if (r->>'property_id')::uuid = p3 then out := out || 'THE DISCLOSURES CHECK MATCHED AN EMPTY ADDRESS; '; end if;
  if (select became_file_at from public.leads where id = l3) is not null then out := out || 'A PLACE-ONLY LEAD BECAME A FILE BY ITSELF; '; end if;
  begin perform public.agent_lead_create('{"kind":"seller"}'); out := out || 'AN EMPTY CAPTURE SAVED; '; exception when others then out := out || 'empty capture refused (' || sqlerrm || '); '; end;
  begin perform public.agent_lead_create('{"kind":"landlord","place":"x"}'); out := out || 'A WRONG KIND SAVED; '; exception when others then null; end;
  begin perform public.agent_lead_create('{"kind":"seller","place":"x","link":"javascript:alert(1)"}'); out := out || 'A BAD LINK SAVED; '; exception when others then null; end;
  -- the address goes on when known, refused while another record holds it
  r := public.agent_lead_save(l3, '{"address":"7 Trial Terrace, Kenmure, Dunedin","said":"Selling privately"}');
  if (select address from public.properties where id = p3) <> '7 Trial Terrace, Kenmure, Dunedin' then out := out || 'THE ADDRESS DIDN''T GO ON; '; end if;
  begin perform public.agent_lead_save(l3, '{"address":"12 Sample Pl, Kenmure"}'); out := out || 'AN ADDRESS ON RECORD WAS TAKEN TWICE; '; exception when others then out := out || 'taken address refused; '; end;
  -- a profile-only property is never put in Removed
  begin perform public.agent_property_shelve(p3, 'remove'); out := out || 'A LEAD''S PROPERTY WENT TO REMOVED; '; exception when others then out := out || 'remove refused (' || sqlerrm || '); '; end;
  begin insert into public.record_shelf (kind, record_id, state, by, label) values ('property', p3, 'removed', 'test', 'x'); out := out || 'THE SHELF TOOK A LEAD''S PROPERTY; '; exception when others then
    if sqlerrm not like '%lead''s property%' then out := out || 'THE SHELF REFUSED FOR ANOTHER REASON: ' || upper(sqlerrm) || '; '; end if; end;
  if exists (select 1 from public.record_shelf where record_id = p3) or (select address from public.properties where id = p3) = '' then out := out || 'THE REFUSED REMOVE LEFT SOMETHING; '; end if;

  -- ── people around them, everything they own, what they want, contact avenues ──
  r := public.agent_lead_person(l1, '{"as":"partner","name":"Partner One","phone":"021 555 0101","phone_got":"given"}'); c2 := (r->>'contact_id')::uuid;
  if not exists (select 1 from public.crm_relationships where from_contact_id = c1 and to_contact_id = c2 and relationship = 'partner') then out := out || 'NO PARTNER; '; end if;
  if (select kind from public.crm_contact_methods where contact_id = c2) <> 'mobile' then out := out || 'A MOBILE IS NOT A MOBILE; '; end if;
  r := public.agent_lead_person(l1, '{"as":"owner","name":"Owner Two","email":"owner.two@example.com","email_got":"given"}'); c3 := (r->>'contact_id')::uuid;
  r := public.agent_contact_method(c1, '{"kind":"social","label":"Messenger","value":"owner.one.sample","got":"found","where":"Facebook group"}');
  if r->>'label' <> 'Messenger' or r->>'got' <> 'found' then out := out || 'A SOCIAL AVENUE WRONG; '; end if;
  r := public.agent_contact_method(c1, '{"kind":"email","value":"owner.one@example.com","got":"given"}');
  if r->>'got' <> 'found' or not (r->>'kept_found')::boolean then out := out || 'A FOUND EMAIL ADDED AGAIN AS GIVEN TURNED GIVEN; '; end if;   -- (third review)
  update public.crm_contact_methods set got = 'found' where contact_id = c1 and kind = 'email';   -- back to found for the First visit check below
  r := public.agent_contact_owns(c1, '{"address":"3 Former Street, Liberton, Dunedin","current":false,"started_on":"2015-02-01","ended_on":"2020-06-30","notes":"Sold 2020"}'); ow := (r->>'property_id')::uuid;
  if not (select profile_only from public.properties where id = ow) or r->>'source' <> 'relab_tim' or (r->>'is_current')::boolean then out := out || 'AN OWNED PROPERTY WRONG ' || r::text || '; '; end if;
  r := public.agent_contact_save(c1, '{"notes":"Met at the school fair","want":{"type":"seller","motivation":"Moving north","timeframe":"Before winter","price_expectation":"850000"}}');
  if (select property_id from public.crm_profiles where contact_id = c1 and profile_type = 'seller') is not null then out := out || 'A LEAD''S WANT IS ON A PROPERTY; '; end if;
  select count(*) into n from public.qa_answers where contact_id = c1 and source = 'seller_profile';
  select count(*) into m from public.qa_answers where source = 'seller_profile' and property_id in (p1, p3);
  out := out || 'seller notes in the bank: ' || n || ', on the property: ' || m || '; ';
  if m <> 0 or exists (select 1 from public.qa_answers where source = 'seller_profile' and contact_id = c1 and by_vendor) then out := out || 'SECOND-HAND WORDS REACHED THE PROPERTY''S ANSWERS; '; end if;
  r := public.agent_contact_save(c2, '{"want":{"type":"buyer","price_min":"500000","price_max":"650000","suburbs":["Kenmure","Mornington"],"bedrooms_min":"3","note":"Needs a garage"}}');
  if (select suburbs from public.crm_profiles where contact_id = c2 and profile_type = 'buyer') <> array['Kenmure', 'Mornington'] then out := out || 'A BUYER''S WANT WRONG; '; end if;

  -- ── touches, the next step, notes ──
  r := public.agent_lead_touch(l1, '{"channel":"door_knock","summary":"Nobody home, left a card"}');
  if r->>'channel' <> 'door_knock' or not exists (select 1 from public.crm_communication_links where lead_id = l1 and contact_id = c1 and property_id = p1) then out := out || 'A TOUCH WRONG; '; end if;
  r := public.agent_lead_touch(l1, '{"channel":"sighting"}'); if r->>'direction' <> 'internal' then out := out || 'A SIGHTING IS NOT INTERNAL; '; end if;
  begin perform public.agent_lead_touch(l1, '{"channel":"pigeon"}'); out := out || 'A WRONG CHANNEL SAVED; '; exception when others then null; end;
  r := public.agent_lead_step(l1, '{"title":"Call after the open home","due_on":"2026-12-08"}');
  r := public.agent_lead_step(l1, '{"title":"Call after the open home, Tuesday","due_on":"2026-12-09"}');
  select count(*) into n from public.crm_tasks where lead_id = l1 and done_at is null;
  if n <> 1 or (select title from public.crm_tasks where lead_id = l1 and done_at is null) <> 'Call after the open home, Tuesday' then out := out || 'MORE THAN ONE OPEN STEP; '; end if;
  r := public.agent_lead_step(l1, '{"done":true,"title":"Send a letter","due_on":"2026-12-12"}');
  out := out || 'steps ' || (select count(*) from public.crm_tasks where lead_id = l1) || ', open ' || (select count(*) from public.crm_tasks where lead_id = l1 and done_at is null) || '; ';
  begin insert into public.crm_tasks (title, lead_id) values ('Second open step', l1); out := out || 'TWO OPEN STEPS ALLOWED; '; exception when others then null; end;
  r := public.agent_lead_note(l1, 'Hedge needs a trim before photos');
  if not exists (select 1 from public.property_notes where prop_key = public.sales_prop_key('12 Sample Place, Kenmure, Dunedin') and audience = 'private') then out := out || 'NO PLACE NOTE; '; end if;
  r := public.agent_lead_create('{"kind":"buyer","place":"Mornington, Kenmure","notes":"Looking for 3 bedrooms","said":"Posted in a buyers group"}'); l4 := (r->>'id')::uuid;
  if (r->>'property_id') is not null then out := out || 'A BUYER LEAD HAS A PROPERTY; '; end if;
  begin perform public.agent_lead_note(l4, 'x'); out := out || 'A NOTE WITH NO ADDRESS SAVED; '; exception when others then null; end;
  begin perform public.agent_lead_touch(l4, '{"channel":"call"}'); out := out || 'A TOUCH WITH NOBODY SAVED; '; exception when others then null; end;

  -- ── close and reopen; lead to contact; the LockedOn tick ──
  r := public.agent_lead_close(l2, 'no_reply', 'Three letters'); if r->>'status' <> 'closed' then out := out || 'CLOSE WRONG; '; end if;
  r := public.agent_lead_reopen(l2); if r->>'status' <> 'open' or r->>'closed_reason' is not null then out := out || 'REOPEN WRONG; '; end if;
  r := public.agent_lead_close(l2, 'sold_other', '');
  select count(*) into n from public.crm_contacts where relationship = 'lead';
  r := public.agent_people(); if r::text like '%' || c1::text || '%' then out := out || 'A LEAD IS ON PEOPLE; '; end if;
  r := public.agent_lead_connect(l1);
  if (select relationship from public.crm_contacts where id = c1) <> 'contact' or (select relationship from public.crm_contacts where id = c3) <> 'contact' or (select temperature from public.crm_contacts where id = c1) <> 'dormant' then out := out || 'CONNECT DIDN''T MAKE THEM CONTACTS; '; end if;
  if (select relationship from public.crm_contacts where id = c2) <> 'lead' then out := out || 'CONNECT CHANGED SOMEONE AROUND THEM; '; end if;
  r := public.agent_people(); if r::text not like '%' || c1::text || '%' then out := out || 'A CONTACT IS NOT ON PEOPLE; '; end if;
  r := public.agent_lead_lockedon(l1, true); if r->>'lockedon_added_at' is null then out := out || 'NO LOCKEDON DATE; '; end if;
  if (select connected_at from public.leads where id = l1) is null or (select became_file_at from public.leads where id = l1) is not null then out := out || 'CONNECTED WRONG; '; end if;

  -- ── council facts fill themselves: council values, chosen automatically, never ticked ──
  insert into public.council_lookups (asked, matched_address, council, status, result, created_by) values ('12 Sample Place, Kenmure, Dunedin', '12 Sample Place, Kenmure, Dunedin', 'Dunedin City Council', 'ok',
    '{"values":[{"key":"title_ref","label":"Title reference","value":"OT1A/100","display":"OT1A/100","source_name":"LINZ","as_of_label":"1 Dec 2026","fetched_at":"2026-12-06T00:00:00Z"},{"key":"land_area","label":"Land area","value":"612.4","display":"612 m²","source_name":"Dunedin City Council","fetched_at":"2026-12-06T00:00:00Z"},{"key":"capital_value","label":"Capital value","value":"780000","display":"$780,000","source_name":"Dunedin City Council","as_of_label":"1 Sep 2025","fetched_at":"2026-12-06T00:00:00Z"}]}', 'test')
    returning id into lk;
  r := public.agent_lead_council(l1, lk);
  out := out || 'council recorded ' || (r->>'recorded') || '; ';
  if (r->>'recorded')::int <> 3 then out := out || 'COUNCIL VALUES NOT RECORDED; '; end if;
  if exists (select 1 from public.property_profile pr join public.property_fact_values f on f.id = pr.value_id where pr.property_id = p1 and f.source = 'council') then out := out || 'A COUNCIL VALUE WAS CHOSEN FOR TIM; '; end if;
  if not exists (select 1 from public.property_fact_values where property_id = p1 and key = 'pLand' and source = 'council' and value = '612'::jsonb) then out := out || 'NO COUNCIL LAND AREA BESIDE; '; end if;
  if (select title_ref from public.properties where id = p1) is not null or (select legal_description from public.properties where id = p1) is not null
     or (select description->>'pLand' from public.properties where id = p1) is not null then out := out || 'A COUNCIL VALUE WAS WRITTEN ONTO THE PROPERTY ROW; '; end if;
  begin perform public.agent_lead_council(l3, lk); out := out || 'A LOOKUP FOR ANOTHER ADDRESS WAS USED; '; exception when others then null; end;

  -- ── the First visit offers the lead's owners (given email only); the property becomes the file; then property_people is written ──
  r := public.agent_lead_people_for(p1);
  out := out || 'offered ' || jsonb_array_length(r) || '; ';
  if r::text like '%owner.one@example.com%' then out := out || 'A FOUND EMAIL WAS OFFERED TO THE FILE; '; end if;
  if r::text not like '%owner.two@example.com%' then out := out || 'A GIVEN EMAIL WAS NOT OFFERED; '; end if;
  fv := gen_random_uuid();
  r := public.agent_fv_start(fv, null, '12 Sample Place, Kenmure, Dunedin', 'address', null, now());
  if (r->>'property_id')::uuid is distinct from p1 and (select property_id from public.first_visits where id = fv) is distinct from p1 then out := out || 'THE FIRST VISIT DIDN''T MATCH THE LEAD''S PROPERTY; '; end if;
  if (select profile_only from public.properties where id = p1) then out := out || 'THE FLAG DIDN''T CLEAR; '; end if;
  if (select became_file_at from public.leads where id = l1) is null then out := out || 'THE LEAD WAS NOT STAMPED; '; end if;
  if (select became_file_at from public.leads where id = l2) is not null then out := out || 'A CLOSED LEAD WAS STAMPED; '; end if;
  if exists (select 1 from public.property_people where property_id = p1) then out := out || 'PROPERTY PEOPLE BEFORE TIM ADDED ANYONE; '; end if;
  r := public.agent_fv_person(fv, gen_random_uuid(), 'Owner Two', 'owner.two@example.com', '', true, null, true);
  if not exists (select 1 from public.property_people where property_id = p1 and lower(email) = 'owner.two@example.com') then out := out || 'TIM''S ADD DIDN''T REACH THE FILE; '; end if;
  begin update public.properties set profile_only = true where id = p1; out := out || 'A FILE WAS MADE PROFILE ONLY AGAIN; '; exception when others then null; end;
  if public.agent_lead_council(l1, lk)->>'file' <> 'true' then out := out || 'COUNCIL FILL RAN ON A FILE; '; end if;

  -- each other start makes the file in the same one place
  r := public.agent_lead_create('{"kind":"seller","address":"4 Example Road, Kenmure, Dunedin"}'); l5 := (r->>'id')::uuid; p4 := (r->>'property_id')::uuid;
  r := public.agent_inspection_start(p4, null);
  if (select profile_only from public.properties where id = p4) or (select became_file_at from public.leads where id = l5) is null then out := out || 'THE DISCLOSURES CHECK DIDN''T MAKE THE FILE; '; end if;
  r := public.agent_lead_create('{"kind":"seller","address":"5 Example Road, Kenmure, Dunedin"}'); p5 := (r->>'property_id')::uuid;
  insert into public.appraisal_views (property_id, address, title) values (p5, '5 Example Road, Kenmure, Dunedin', 'Market appraisal');
  if (select profile_only from public.properties where id = p5) then out := out || 'AN APPRAISAL DIDN''T MAKE THE FILE; '; end if;
  r := public.agent_lead_create('{"kind":"seller","address":"6 Example Road, Kenmure, Dunedin"}'); p5 := (r->>'property_id')::uuid;
  insert into public.prelistings (address, contact_name, contact_email, property_id) values ('6 Example Road, Kenmure, Dunedin', 'Owner Six', 'owner.six@example.com', p5);
  if (select profile_only from public.properties where id = p5) then out := out || 'QUESTIONS BEFORE WE MEET DIDN''T MAKE THE FILE; '; end if;
  r := public.agent_lead_create('{"kind":"seller","address":"8 Example Road, Kenmure, Dunedin"}'); p5 := (r->>'property_id')::uuid;
  insert into public.agreements (address, property_id) values ('8 Example Road, Kenmure, Dunedin', p5);
  if (select profile_only from public.properties where id = p5) then out := out || 'AN AGREEMENT DIDN''T MAKE THE FILE; '; end if;
  out := out || 'files made by work: ' || (select count(*) from public.leads where became_file_at is not null) || '; ';

  -- reading
  r := public.agent_lead_get(l1);
  if jsonb_array_length(r->'touches') <> 2 or jsonb_array_length(r->'steps') <> 2 or jsonb_array_length(r->'owners') <> 1 or jsonb_array_length(r->'around') <> 1 or jsonb_array_length(r->'place_notes') <> 1 then out := out || 'THE LEAD READS WRONG ' || left(r::text, 300) || '; '; end if;
  r := public.agent_person_get(c1);
  if jsonb_array_length(r->'owns') <> 2 or jsonb_array_length(r->'wants') <> 1 or jsonb_array_length(r->'methods') <> 2 then out := out || 'THE PERSON READS WRONG ' || left(r::text, 300) || '; '; end if;
  r := public.agent_leads(); out := out || 'leads ' || jsonb_array_length(r) || '; ';
  r := public.agent_contact_owns(c1, jsonb_build_object('remove', true, 'id', (select id from public.crm_property_links where contact_id = c1 and property_id = ow)));
  begin perform public.agent_contact_owns(c1, jsonb_build_object('remove', true, 'id', (select id from public.crm_property_links where contact_id = c1 and property_id = p1))); out := out || 'A LEAD''S OWNER LINK WAS REMOVED AS TYPED; '; exception when others then null; end;

  -- ── a found email reads nothing; a given email and an email with no mark read what they read before ──
  perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address) values ('20 Vendor Way, Kenmure, Dunedin') returning id into vp;
  insert into public.property_people (property_id, position, legal_name, email, role, source) values (vp, 1, 'Vendor One', 'given.one@example.com', 'owner', 'agent');
  select contact_id into vc from public.property_people where property_id = vp;
  if vc is null then select contact_id into vc from public.person_links where source = 'property_people' and property_id = vp; end if;
  insert into public.qa_answers (question_key, property_id, contact_id, value, source, source_ref, by_vendor) values ('motivation', vp, vc, '"Ready to move"', 'quiet_list_seller_form', gen_random_uuid(), true);
  insert into public.prelistings (address, contact_name, contact_email, property_id) values ('20 Vendor Way, Kenmure, Dunedin', 'Vendor Pl', 'pl.vendor@example.com', vp) returning id into vpl;
  insert into public.qa_answers (question_key, property_id, contact_id, value, source, source_ref, by_vendor) values ('other_agents_spoken', vp, (select contact_id from public.person_links where source = 'prelisting' and source_id = vpl), '"No"', 'questionnaire', vpl, true)
    on conflict (question_key, source, source_ref) do nothing;
  insert into public.property_documents (property_id, kind, name, path, source, bucket) values (vp, 'LIM report', 'lim.pdf', 'properties/' || vp || '/docs/x-lim.pdf', 'uploaded', 'property-files') returning id into vq;
  perform public.agent_repo_share(vq, true);   -- shared with the vendors, so a vendor's list has it
  perform public.agent_contact_method(vc, '{"kind":"email","value":"found.one@example.com","got":"found","where":"Relab"}');
  perform public.agent_contact_method(vc, '{"kind":"email","value":"given.two@example.com","got":"given"}');
  perform public.agent_contact_method((select contact_id from public.person_links where source = 'prelisting' and source_id = vpl), '{"kind":"email","value":"found.two@example.com","got":"found"}');
  -- as each email signs in: the answers they read, whether the property is theirs, its profile, its documents
  foreach x in array array[vendor_claims, given2_claims, found_claims, found2_claims, plv_claims] loop
    perform set_config('request.jwt.claims', x, true);
    execute 'set local role authenticated';
    select count(*) into n from public.qa_answers where property_id = vp; select count(*) into m from public.properties where id = vp;
    execute 'reset role';
    b := public.is_property_party(vp);
    begin select count(*) into k from public.vendor_repo_list(vp); exception when others then k := 0; end;
    if (x::jsonb->>'email') like 'found%' and k <> 0 then out := out || 'A FOUND EMAIL LISTED THE DOCUMENTS; '; end if;
    out := out || (x::jsonb->>'email') || ' answers ' || n || ' property ' || m || ' party ' || b || ' docs ' || k || '; ';
    if (x::jsonb->>'email') like 'found%' and (n <> 0 or m <> 0 or b) then out := out || 'A FOUND EMAIL READ ' || upper(x::jsonb->>'email') || '''S ANSWERS OR PROPERTY; '; end if;
    if (x::jsonb->>'email') like 'found%' then begin if jsonb_array_length(coalesce(public.my_property_profile(vp)->'facts', '[]')) > 0 then out := out || 'A FOUND EMAIL READ THE PROFILE; '; end if; exception when others then null; end; end if;
    if (x::jsonb->>'email') in ('given.one@example.com', 'given.two@example.com') and n <> 1 then out := out || 'A GIVEN OR UNMARKED EMAIL LOST ITS ANSWERS (' || upper(x::jsonb->>'email') || ' ' || n || '); '; end if;
    if (x::jsonb->>'email') = 'pl.vendor@example.com' and n < 1 then out := out || 'THE QUESTIONNAIRE CONTACT LOST THEIR ANSWERS; '; end if;
  end loop;
  -- (second review) a found mark never lands on a vendor's own email: by capture, by "Add a way to reach them", or by a join
  perform set_config('request.jwt.claims', agent, true);
  r := public.agent_lead_create(jsonb_build_object('kind', 'seller', 'property_id', vp, 'name', 'Vendor One', 'email', 'given.one@example.com', 'email_got', 'found', 'email_where', 'Facebook'));
  if (r->'person'->>'contact_id')::uuid is distinct from vc then out := out || 'THE CAPTURE DID NOT FIND THE VENDOR''S RECORD; '; end if;
  perform public.agent_contact_method(vc, '{"kind":"email","value":"given.one@example.com","got":"found","where":"Relab"}');
  insert into public.crm_contacts (display_name) values ('Vendor One') returning id into ca;
  perform public.agent_contact_method(ca, '{"kind":"email","value":"given.one@example.com","got":"found","where":"Facebook"}');
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (ca, 'lead', gen_random_uuid(), 'new', 'Check', vc) returning id into lnk;
  perform public.agent_person_link_resolve(lnk, true);
  x := (select coalesce(got, 'no mark') from public.crm_contact_methods where contact_id = vc and value_norm = 'given.one@example.com');
  out := out || 'vendor email after capture, add and join: ' || x || '; ';
  if x <> 'no mark' then out := out || 'A FOUND MARK LANDED ON A VENDOR''S EMAIL; '; end if;
  perform set_config('request.jwt.claims', vendor_claims, true); execute 'set local role authenticated';
  select count(*) into n from public.qa_answers where property_id = vp; execute 'reset role';
  if n <> 1 then out := out || 'THE VENDOR LOST THEIR ANSWERS (' || n || '); '; end if;
  perform set_config('request.jwt.claims', agent, true);
  -- (third review) found never turns given by a capture or an add, whatever is sent: only Tim's own act on that avenue
  r2 := public.agent_lead_person((r->>'id')::uuid, jsonb_build_object('as', 'owner', 'contact_id', vc, 'email', 'found.one@example.com'));   -- default: given
  if not coalesce((r2->>'kept_found')::boolean, false) then out := out || 'ADD SOMEONE DID NOT SAY IT WAS ALREADY FOUND; '; end if;
  r2 := public.agent_contact_method(vc, '{"kind":"email","value":"found.one@example.com","got":"given"}');
  if not coalesce((r2->>'kept_found')::boolean, false) then out := out || 'ADD A WAY DID NOT SAY IT WAS ALREADY FOUND; '; end if;
  x := (select got from public.crm_contact_methods where contact_id = vc and value_norm = 'found.one@example.com');
  out := out || 'found after capture and add as given: ' || x || '; ';
  if x <> 'found' then out := out || 'A FOUND EMAIL TURNED GIVEN WITHOUT TIM CHOOSING IT; '; end if;
  perform set_config('request.jwt.claims', found_claims, true); execute 'set local role authenticated';
  select count(*) into n from public.qa_answers where property_id = vp; execute 'reset role';
  if n <> 0 then out := out || 'THE FOUND EMAIL READ ANSWERS (' || n || '); '; end if;
  perform set_config('request.jwt.claims', agent, true);
  begin perform public.agent_contact_method(vc, jsonb_build_object('given_now', true, 'id', (select id from public.crm_contact_methods where contact_id = vc and value_norm = 'given.one@example.com')));
    out := out || 'AN UNMARKED AVENUE WAS MARKED GIVEN BY THE FOUND-ONLY ACT; '; exception when others then null; end;
  perform public.agent_contact_method(vc, jsonb_build_object('given_now', true, 'id', (select id from public.crm_contact_methods where contact_id = vc and value_norm = 'found.one@example.com')));
  if (select got from public.crm_contact_methods where contact_id = vc and value_norm = 'found.one@example.com') <> 'given' then out := out || 'FOUND DID NOT BECOME GIVEN; '; end if;
  perform set_config('request.jwt.claims', found_claims, true); execute 'set local role authenticated';
  select count(*) into n from public.qa_answers where property_id = vp; execute 'reset role';
  out := out || 'found.one after "given now" reads ' || n || '; ';
  if n < 1 then out := out || 'GIVEN NOW, THE EMAIL STILL READS NOTHING; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  -- a former owner named on a lead: the link the file ended stays ended
  insert into public.crm_contacts (display_name) values ('Former Owner') returning id into cb;
  insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, source) values (cb, vp, 'owner', false, '2010-01-01', '2020-01-01', 'property_people');
  perform public.agent_lead_person((r->>'id')::uuid, jsonb_build_object('as', 'owner', 'contact_id', cb));
  if (select is_current from public.crm_property_links where contact_id = cb and property_id = vp and role = 'owner') then out := out || 'A FORMER OWNER WAS MADE CURRENT AGAIN; '; end if;
  -- a place that is a file takes no place note from its lead
  begin perform public.agent_lead_note((r->>'id')::uuid, 'x'); out := out || 'A FILE TOOK A NOTE FROM ITS LEAD; '; exception when others then null; end;

  perform set_config('request.jwt.claims', agent, true);
  -- joining two records keeps a found email marked found
  insert into public.crm_contacts (display_name) values ('Doubt One') returning id into ca;
  insert into public.crm_contacts (display_name) values ('Doubt Two') returning id into cb;
  perform public.agent_contact_method(ca, '{"kind":"email","value":"doubt.one@example.com","got":"found","where":"Facebook"}');
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (ca, 'lead', gen_random_uuid(), 'new', 'Check', cb) returning id into lnk;
  perform public.agent_person_link_resolve(lnk, true);
  if (select got from public.crm_contact_methods where contact_id = cb and value_norm = 'doubt.one@example.com') is distinct from 'found'
     or (select found_where from public.crm_contact_methods where contact_id = cb and value_norm = 'doubt.one@example.com') is distinct from 'Facebook' then out := out || 'JOINING LOST THE FOUND MARK; '; end if;

  -- signed records untouched
  select count(*), md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig1, sigsha1 from public.signatures;
  select md5(pg_get_functiondef('public.guard_signed_agreement()'::regprocedure)) into g1;
  out := out || 'guard ' || left(g1, 8) || '; ';
  if sig1 <> sig0 or sigsha1 <> sigsha or g1 <> g0 then out := out || 'A SIGNED RECORD OR GUARD CHANGED; '; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
