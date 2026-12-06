-- 060: Works with no signal, part 2 of the Leads follow-up (Tim, 7 December 2026: "Yes. Save offline"; brief "Works with no signal").
--
-- What changes:
--   * Quick capture saves with no signal: the capture is kept on Tim's phone and sent by itself when the signal returns (or when he
--     taps "Send now"). Every capture carries a key made on the phone, leads.client_key, so a send whose reply was lost (the signal
--     dropped after the database had saved it) and is sent again can never make a second lead.
--   * agent_lead_create is replaced FROM ITS LIVE DEFINITION (read with pg_get_functiondef on 7 December 2026; its body has the same
--     md5 as 059's file, 3710ea71a0191d261227b5bdd5a33010) with one change, every added line marked 060:
--       - a key on a lead that already exists returns that lead in the same shape as a fresh save, plus already_saved, and makes or
--         changes nothing (no second person, place, contact avenue, note, touch or step);
--       - otherwise the key is stored on the new lead; no key behaves exactly as before;
--       - two sends of one key at once: both take the same lock, so the second finds the first's lead. The unique index is the
--         backstop: if the key is somehow taken anyway, everything this call made is undone and the existing lead is returned.
--   * agent_lead_met is dropped. Unused since the follow-up (Tim's rule, 7 December 2026: "Here" at the First visit only marks a person
--     present; they stay a lead until he taps "I've connected"). Nothing in the page, the functions or the tests calls it.
--
-- Otherwise additive: one nullable column with a length check and a unique index; existing leads keep no key. Grants as before: Tim only
-- (is_agent()), security definer, search_path public, closed to PUBLIC and anon, open to signed-in users. Signed records, signatures,
-- fingerprints and their triggers are not touched.

alter table public.leads add column client_key text check (client_key is null or client_key ~ '^[A-Za-z0-9_-]{8,64}$');
comment on column public.leads.client_key is 'The key quick capture made on the phone for this lead (060): the same key sent again returns this lead.';
create unique index leads_client_key on public.leads (client_key) where client_key is not null;

-- quick capture: seller or buyer, a place or address (or a property Tim chose), a line of notes, a link, who told him, and optionally
-- the person. Saved at once; the council lookup and everything else come after. (060: with the phone's key, a repeat is the same lead.)
create or replace function public.agent_lead_create(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare k text := coalesce(p->>'kind', ''); pl text; ad text; pid uuid; lid uuid; matched boolean := false; made boolean := false; person jsonb := null;
  ck text := nullif(btrim(coalesce(p->>'client_key', '')), ''); again jsonb;   -- 060
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  -- 060: a capture sent again with the same key (the phone never heard the first reply) is that lead, returned in the same shape with
  -- already_saved, and nothing is made or changed. Two sends of one key at once wait on the same lock, so the second sees the first.
  if ck is not null and ck !~ '^[A-Za-z0-9_-]{8,64}$' then raise exception 'That capture key is not right'; end if;   -- 060
  if ck is not null then perform pg_advisory_xact_lock(hashtext('lead-key:' || ck)); select jsonb_build_object('id', l.id, 'property_id', l.property_id, 'matched', l.property_id is not null, 'made', false, 'person', case when l.contact_id is null then null else jsonb_build_object('contact_id', l.contact_id, 'matched_by', 'record', 'doubt', null, 'kept_found', false) end, 'file', l.property_id is not null and not coalesce((select profile_only from public.properties where id = l.property_id), false), 'already_saved', true) into again from public.leads l where l.client_key = ck; end if;   -- 060
  if again is not null then return again; end if;   -- 060
  begin   -- 060: everything below is undone if the key turns out to be taken (the unique index is the backstop)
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
  if ck is not null then update public.leads set client_key = ck where id = lid; end if;   -- 060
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
  exception when unique_violation then   -- 060
    if ck is not null then select jsonb_build_object('id', l.id, 'property_id', l.property_id, 'matched', l.property_id is not null, 'made', false, 'person', case when l.contact_id is null then null else jsonb_build_object('contact_id', l.contact_id, 'matched_by', 'record', 'doubt', null, 'kept_found', false) end, 'file', l.property_id is not null and not coalesce((select profile_only from public.properties where id = l.property_id), false), 'already_saved', true) into again from public.leads l where l.client_key = ck; end if;   -- 060
    if again is null then raise; end if;   -- 060
    return again;   -- 060
  end;   -- 060
end $$;

revoke all on function public.agent_lead_create(jsonb) from public, anon;
grant execute on function public.agent_lead_create(jsonb) to authenticated;

-- ───── unused since the follow-up: "Here" at the First visit no longer makes anyone a contact ─────
drop function public.agent_lead_met(uuid, uuid);
