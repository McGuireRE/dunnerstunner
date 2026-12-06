-- 059: Leads pass 1, with full contact and property profiles (Tim, 4 to 6 December 2026; brief "Leads pass 1", 6 December 2026).
--
-- What changes:
--   * A lead is one new record, leads: a seller Tim spots (a place, and the owners if known) or a buyer looking. Tim alone reads it;
--     only the agent_lead_* functions below write it.
--   * A seller lead's property is a real property row marked profile_only, so the property profile, the council lookup, the photos
--     and documents store and the notes are reused unchanged. It is left out of every list of property files (in the page). It becomes
--     a file in one place: when a first visit, disclosures check, appraisal, agreement or Questions before we meet is started on it,
--     trigger lead_becomes_file clears the mark and stamps the lead became_file_at. Nothing is copied. A property is made profile only
--     only by these functions (never by a direct write), never made profile only again once a file, and never put in Removed (058).
--   * A lead's people live only in the agent-only person record (crm_contacts and its methods, relationships, property links and
--     profiles, and one person_links row with the new source 'lead'). Nothing here writes property_people, prelistings or
--     agreement_people, the lists that open a vendor's own page, and nothing here sends an email, a text or a notification.
--   * Person labels: crm_contacts.relationship (lead, contact, customer, client; default contact, so the existing people are unchanged)
--     and temperature (dormant, warming, timeframe, in_transaction; default dormant).
--   * Contact avenues: crm_contact_methods.got (given or found; existing rows stay null), found_where, found_on. Opt-outs and marketing
--     consent are untouched.
--   * Touches: crm_communications' channel check gains door_knock, direct_message and sighting; crm_communication_links gains lead_id.
--     Next step: crm_tasks gains lead_id, one open step per lead.
--   * Photos and documents: one new kind, "Post or listing screenshot" (agency papers, never shared, never exported).
--
-- Two existing functions are tightened (after the independent review of b035910, 6 December 2026), each from its LIVE definition with only
-- the one change: qa_mine (the vendor policy on qa_answers) no longer accepts an email Tim found, only one given or one with no mark, so a
-- found email never reads a vendor's answers; agent_person_link_resolve carries got, found_where and found_on when it joins two records,
-- so a found email stays marked found.
--
-- Otherwise additive: one table, new columns, two widened checks (person_links.source gains 'lead'; crm_communications.channel gains
-- three channels), one new kind, new functions and triggers. Apart from the two functions above (qa_mine and agent_person_link_resolve,
-- each tightened, never loosened), no existing function, trigger or policy is changed or replaced. Signed records,
-- signatures and fingerprints are not touched. Applying it moves nothing: every existing property stays a file, every existing person
-- stays a contact, and the leads table starts empty.

-- ───── the mark on a property, and its guards ─────
alter table public.properties add column profile_only boolean not null default false;
comment on column public.properties.profile_only is 'A lead''s property (059): a profile, not a property file. Cleared by lead_becomes_file when work starts on it.';

-- only the lead functions make a property profile only (they set app.lead_make for the moment they insert it); a file is never made
-- profile only, so a direct write can never hide a property file from Tim's lists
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

-- a lead's property is not a file, so it is never put in Removed (058); removed files and leads never meet
create or replace function public.guard_shelf_profile_only() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.kind = 'property' and exists (select 1 from public.properties p where p.id = new.record_id and p.profile_only) then
    raise exception 'This is a lead''s property, not a property file, so it isn''t removed here';
  end if;
  return new;
end $$;
revoke all on function public.guard_shelf_profile_only() from public, anon, authenticated;
create trigger record_shelf_profile_only before insert on public.record_shelf for each row execute function public.guard_shelf_profile_only();

-- ───── the lead ─────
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

-- ───── person labels, contact avenues, touches, next steps ─────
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

-- a screenshot of the post or listing that started a lead: Tim's own paper, never shared with vendors and never exported
insert into public.repo_kinds (kind, folder, position, shareable, exportable) values ('Post or listing screenshot', 'agency', 217, false, false);
-- a place note written from a lead knows its lead, so it moves with the lead's property when Tim corrects the address
alter table public.property_notes add column lead_id uuid references public.leads(id) on delete set null;

-- ───── a lead's property becomes the file (one place) ─────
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

-- ───── helpers (internal) ─────
create or replace function public.lead_text(p jsonb, k text, n int) returns text language plpgsql immutable set search_path = public as $$
declare v text := btrim(regexp_replace(coalesce(p->>k, ''), '[[:cntrl:]]', ' ', 'g'));
begin
  if length(v) > n then raise exception 'That is too long (% characters at most)', n; end if;
  return v;
end $$;
create or replace function public.lead_addr(t text) returns text language sql immutable set search_path = public as $$
  select btrim(regexp_replace(coalesce(t, ''), '\s+', ' ', 'g'));
$$;
-- the property at an address, as the first visit and the disclosures check match it (the same address written the same), else a new
-- profile-only property; an empty address always makes a new one. The same lock as agent_fv_start, so the two never make two records.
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
-- one way to reach a person (email, mobile, phone, address, website, social), with how Tim got it. The mark only ever moves towards
-- given (second review, 6 December 2026): found is set only on a row made here as found; a row with no mark (it came from a file or a
-- form) or marked given is never made found. A found row is never changed here, whatever is sent (third review): it becomes given only
-- by Tim's own act on that avenue (agent_contact_method with given_now). An unmarked row may take "given".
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
    -- (third review) an existing mark is never changed here: found stays found whatever is sent (it becomes given only by Tim's own
    -- act on that avenue, agent_contact_method with given_now); only an unmarked row may take "given"
    got = case when m.got is null and excluded.got = 'given' then 'given' else m.got end,
    label = coalesce(m.label, excluded.label),
    found_where = case when m.got = 'found' then coalesce(m.found_where, excluded.found_where) else m.found_where end,
    found_on = case when m.got = 'found' then coalesce(m.found_on, excluded.found_on) else m.found_on end
  returning id into mid;
  return mid;
end $$;
revoke all on function public.lead_text(jsonb, text, int), public.lead_addr(text), public.lead_property_for(text),
  public.lead_method(uuid, text, text, text, text, text, date) from public, anon, authenticated;

-- ───── Tim's functions ─────
-- quick capture: seller or buyer, a place or address (or a property Tim chose), a line of notes, a link, who told him, and optionally
-- the person. Saved at once; the council lookup and everything else come after.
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
  -- Leads holds only what has no file yet: a lead at an address that is already a property file is "Now a property file" at once
  if pid is not null and not (select profile_only from public.properties where id = pid) then update public.leads set became_file_at = now() where id = lid; end if;
  if coalesce(btrim(p->>'name'), '') <> '' or coalesce(btrim(p->>'email'), '') <> '' or coalesce(btrim(p->>'phone'), '') <> '' or coalesce(btrim(p->>'social'), '') <> '' then
    person := public.agent_lead_person(lid, jsonb_build_object('as', 'main', 'name', p->>'name', 'email', p->>'email', 'email_got', coalesce(p->>'email_got', 'given'),
      'email_where', p->>'email_where', 'phone', p->>'phone', 'phone_got', coalesce(p->>'phone_got', 'given'), 'phone_where', p->>'phone_where',
      'social', p->>'social', 'social_label', p->>'social_label', 'social_got', coalesce(p->>'social_got', p->>'email_got', 'given'), 'social_where', coalesce(p->>'social_where', p->>'email_where')));
  end if;
  -- file: the place is already a property file (the page then keeps a screenshot off it and says where to add it)
  return jsonb_build_object('id', lid, 'property_id', pid, 'matched', matched, 'made', made, 'person', person,
    'file', pid is not null and not coalesce((select profile_only from public.properties where id = pid), false));
end $$;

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
  if a = 'main' then
    -- "the person to connect with instead": the first person's owner link from this lead ends, so they are no longer offered at the First
    -- visit or made a contact on connect (Tim adds them back as another owner if they still own it)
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

-- a person's own details: their notes and the name Tim shows them by; and what they want (one seller and one buyer want each,
-- saved with no property, so a lead's second-hand notes never become a property's answers through qa_from_profile)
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

-- add or take away one way to reach a person (Tim's own and the lead's only; a method another list wrote stays)
create or replace function public.agent_contact_method(p_contact uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare mid uuid; m public.crm_contact_methods; kf boolean; fnd uuid[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not exists (select 1 from public.crm_contacts where id = p_contact and archived_at is null) then raise exception 'Person not found'; end if;
  -- (third review) the one way a found avenue becomes given: Tim says, on that avenue, that they have given it to him now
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
  -- the avenues already marked found before this call: one sent again keeps its mark, and the page says "You already have this as found"
  fnd := array(select x.id from public.crm_contact_methods x where x.contact_id = p_contact and x.got = 'found');
  mid := public.lead_method(p_contact, coalesce(p->>'kind', ''), p->>'value', p->>'label', p->>'got', p->>'where',
    case when coalesce(p->>'on', '') ~ '^\d{4}-\d{2}-\d{2}$' then (p->>'on')::date end);
  if mid is null then raise exception 'Type it first'; end if;
  kf := mid = any(fnd);
  return (select to_jsonb(x) || jsonb_build_object('kept_found', coalesce(kf, false)) from public.crm_contact_methods x where x.id = mid);
end $$;

-- everything a person owns now or owned before, from Tim's Relab lookups typed in: each a profile-only property (or the property on
-- record at that address), linked as owner with the dates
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

-- one touch in one tap: the channel, when (now unless he says), and a line of words if he wants. Nothing is sent.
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

-- the one next step with a date: set or change it, or tick it done (finished steps stay as history)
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

-- close with a reason (kept under Closed), and reopen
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

-- lead to contact: Tim has connected. The person to connect with (and the lead's other owners) who were leads become contacts,
-- dormant; the lead stays on Leads, marked Connected, until its property becomes a file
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
-- the "Added to LockedOn" tick and its date (Tim adds them himself for now; nothing is sent to LockedOn)
create or replace function public.agent_lead_lockedon(p_id uuid, p_on boolean) returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.leads set lockedon_added_at = case when p_on then coalesce(lockedon_added_at, now()) end where id = p_id;
  if not found then raise exception 'Lead not found'; end if;
  return (select to_jsonb(x) from public.leads x where x.id = p_id);
end $$;

-- council facts fill themselves: a stored lookup that fits the lead's address is recorded on the property profile as council values
-- with source and date, BESIDE (never chosen, never written onto the property row), the way a property file keeps council values Tim
-- hasn't used. Tim uses them with "Use these" on the Public records card or "Use this" on the profile. Only while it is a lead's profile.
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

-- a private note on the place, in the one home for notes on an address (054's property_notes, keyed by the address); needs an address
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

-- ───── reading (Tim only) ─────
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
-- People (after the independent review): what the list showed before stays (it reads property_people); this adds only people who came
-- through a lead and are now a contact, customer or client (never anyone still a lead, never someone whose only links are to files in
-- Removed). Solicitors, offer signers and other unlinked contacts join People in P4, not here.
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
-- the First visit's "Who's here": the people on open leads for this property, to add with a tap (the name, a phone, and an email only
-- if it was given; a found email is never carried)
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

-- ───── a lead's person met at the First visit ─────
-- When Tim taps "Here" for a lead's person on the First visit, he has met them: they become a contact, dormant, exactly as "I've
-- connected" makes them (only a person who is a current owner on an open lead for this property, and only if still a lead)
create or replace function public.agent_lead_met(p_property uuid, p_contact uuid) returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.crm_contacts set relationship = 'contact', temperature = 'dormant'
   where id = p_contact and relationship = 'lead'
     and exists (select 1 from public.leads l join public.crm_property_links x on x.property_id = l.property_id and x.contact_id = p_contact and x.role = 'owner' and x.is_current and x.source = 'lead'
                  where l.property_id = p_property and l.status = 'open');
  return jsonb_build_object('contact', found);
end $$;

-- ───── two existing functions, tightened (each the LIVE definition read on 6 December 2026, with only the change marked 059) ─────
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

-- ───── privileges: Tim's functions to signed-in users (each checks is_agent()); the helpers to nobody ─────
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
