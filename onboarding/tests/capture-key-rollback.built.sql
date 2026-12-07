-- Rollback test for migration 060 (Works with no signal: the capture key). Run with onboarding/tests/capture-key-rollback.js, which puts
-- the whole migration inside the block, runs the checks and then raises, which undoes it all. Nothing is kept. Needs 059 applied first
-- (on live it is; on the local stand-in chain: tests/leads-standin.sql, then 058, then 059). The output is the exception message:
-- values in lower case; a line in CAPITALS means a value was wrong or something that should have been refused was allowed. The agent
-- is simulated with request.jwt.claims. Made-up names and addresses only ("Owner One", "21 Signal Street"); nothing sends email.
do $t$
declare out text := ''; r jsonb; r2 jsonb; r3 jsonb; n int; c0 jsonb; c1 jsonb; b0 text; b1 text; a0 text; ok boolean;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  sig0 bigint; sigsha text; sig1 bigint; sigsha1 text; g0 text; g1 text; leads0 bigint;
begin
  select count(*), md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig0, sigsha from public.signatures;
  select md5(pg_get_functiondef('public.guard_signed_agreement()'::regprocedure)) into g0;
  select prosrc into b0 from pg_proc where oid = 'public.agent_lead_create(jsonb)'::regprocedure;
  select coalesce(proacl::text, '') into a0 from pg_proc where oid = 'public.agent_lead_create(jsonb)'::regprocedure;
  select count(*) into leads0 from public.leads;
  if to_regprocedure('public.agent_lead_met(uuid,uuid)') is null then out := out || 'AGENT_LEAD_MET WAS ALREADY GONE; '; end if;

  execute $mig$-- 060: Works with no signal, part 2 of the Leads follow-up (Tim, 7 December 2026: "Yes. Save offline"; brief "Works with no signal").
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
$mig$;

  -- the function is the file's, and differs from before only by the lines marked 060 (comment lines aside)
  select prosrc into b1 from pg_proc where oid = 'public.agent_lead_create(jsonb)'::regprocedure;
  if md5(b1) <> md5($b$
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
end $b$) then out := out || 'AGENT_LEAD_CREATE IS NOT THE FILE''S; '; end if;
  if md5(regexp_replace(regexp_replace(b1, E'\\n[^\\n]*-- 060[^\\n]*', '', 'g'), E'\\n[ ]*--[^\\n]*', '', 'g')) <> md5(regexp_replace(b0, E'\\n[ ]*--[^\\n]*', '', 'g')) then out := out || 'AGENT_LEAD_CREATE CHANGED MORE THAN THE 060 LINES; '; end if;
  out := out || 'body ' || left(md5(b1), 8) || ' (before ' || left(md5(b0), 8) || '); ';
  -- the same security as before
  select p.prosecdef and p.proconfig = array['search_path=public'] into ok from pg_proc p where p.oid = 'public.agent_lead_create(jsonb)'::regprocedure;
  if not ok then out := out || 'NOT SECURITY DEFINER WITH ITS SEARCH PATH; '; end if;
  if has_function_privilege('anon', 'public.agent_lead_create(jsonb)', 'execute') or not has_function_privilege('authenticated', 'public.agent_lead_create(jsonb)', 'execute') then out := out || 'GRANTS CHANGED; '; end if;
  if (select coalesce(proacl::text, '') from pg_proc where oid = 'public.agent_lead_create(jsonb)'::regprocedure) <> a0 then out := out || 'THE ACL CHANGED: ' || a0 || '; '; end if;
  if to_regprocedure('public.agent_lead_met(uuid,uuid)') is not null then out := out || 'AGENT_LEAD_MET STILL THERE; '; end if;
  if not exists (select 1 from pg_indexes where tablename = 'leads' and indexname = 'leads_client_key' and indexdef ilike '%unique%where (client_key is not null)%') then out := out || 'NO UNIQUE INDEX ON THE KEY; '; end if;
  if (select count(*) from public.leads where client_key is not null) <> 0 or (select count(*) from public.leads) <> leads0 then out := out || 'APPLYING IT CHANGED A LEAD; '; end if;

  perform set_config('request.jwt.claims', agent, true);
  -- not an agent: refused before anything, key or not
  perform set_config('request.jwt.claims', json_build_object('email', 'owner.one@example.com', 'sub', '33333333-3333-3333-3333-333333333333', 'role', 'authenticated')::text, true);
  begin perform public.agent_lead_create('{"kind":"buyer","place":"Opoho","client_key":"k-stranger-0001"}'); out := out || 'A STRANGER SAVED A LEAD; '; exception when others then null; end;
  perform set_config('request.jwt.claims', agent, true);

  -- the counts that must not move on a repeat
  c0 := jsonb_build_object('leads', (select count(*) from public.leads), 'props', (select count(*) from public.properties), 'people', (select count(*) from public.crm_contacts),
    'avenues', (select count(*) from public.crm_contact_methods), 'plinks', (select count(*) from public.person_links), 'owners', (select count(*) from public.crm_property_links),
    'notes', (select count(*) from public.property_notes), 'touches', (select count(*) from public.crm_communications), 'steps', (select count(*) from public.crm_tasks));

  -- a key: one lead, the key on it
  r := public.agent_lead_create('{"kind":"seller","address":"21 Signal Street, Kenmure, Dunedin","notes":"Kept on the phone","name":"Owner One","phone":"021 555 0101","email":"owner.one@example.com","client_key":"7f1c2a9e-0b1d-4c55-9a77-000000000001"}');
  if (select client_key from public.leads where id = (r->>'id')::uuid) is distinct from '7f1c2a9e-0b1d-4c55-9a77-000000000001' then out := out || 'THE KEY IS NOT ON THE LEAD; '; end if;
  if r ? 'already_saved' then out := out || 'A FIRST SAVE SAYS ALREADY SAVED; '; end if;
  c1 := jsonb_build_object('leads', (select count(*) from public.leads), 'props', (select count(*) from public.properties), 'people', (select count(*) from public.crm_contacts),
    'avenues', (select count(*) from public.crm_contact_methods), 'plinks', (select count(*) from public.person_links), 'owners', (select count(*) from public.crm_property_links),
    'notes', (select count(*) from public.property_notes), 'touches', (select count(*) from public.crm_communications), 'steps', (select count(*) from public.crm_tasks));
  out := out || 'first send ' || (c1->>'leads')::int - (c0->>'leads')::int || ' lead, ' || (c1->>'people')::int - (c0->>'people')::int || ' person; ';
  -- the same key again (even with other words): the same lead, the same shape, already_saved, nothing made or changed
  r2 := public.agent_lead_create('{"kind":"seller","address":"99 Other Street, Kenmure, Dunedin","notes":"Different words","name":"Owner Nine","phone":"021 555 0199","client_key":"7f1c2a9e-0b1d-4c55-9a77-000000000001"}');
  if r2->>'id' <> r->>'id' or r2->>'property_id' is distinct from r->>'property_id' or (r2->>'already_saved') <> 'true' or (r2->>'file') is distinct from (r->>'file')
     or (r2->'person'->>'contact_id') is distinct from (r->'person'->>'contact_id') then out := out || 'THE REPEAT IS NOT THE SAME LEAD: ' || r2::text || '; '; end if;
  if not (r2 ?& array['id', 'property_id', 'matched', 'made', 'person', 'file']) then out := out || 'THE REPEAT IS NOT IN THE SAME SHAPE; '; end if;
  if jsonb_build_object('leads', (select count(*) from public.leads), 'props', (select count(*) from public.properties), 'people', (select count(*) from public.crm_contacts),
    'avenues', (select count(*) from public.crm_contact_methods), 'plinks', (select count(*) from public.person_links), 'owners', (select count(*) from public.crm_property_links),
    'notes', (select count(*) from public.property_notes), 'touches', (select count(*) from public.crm_communications), 'steps', (select count(*) from public.crm_tasks)) <> c1 then out := out || 'THE REPEAT MADE SOMETHING; '; end if;
  if (select notes from public.leads where id = (r->>'id')::uuid) <> 'Kept on the phone' then out := out || 'THE REPEAT CHANGED THE LEAD; '; end if;
  if exists (select 1 from public.properties where address ilike '99 Other Street%') or exists (select 1 from public.crm_contacts where display_name = 'Owner Nine') then out := out || 'THE REPEAT MADE A PLACE OR A PERSON; '; end if;
  out := out || 'repeat same id ' || (r2->>'id' = r->>'id') || '; ';

  -- no key: exactly as before (two saves, two leads, no key)
  r := public.agent_lead_create('{"kind":"buyer","place":"Opoho","notes":"No key"}');
  r2 := public.agent_lead_create('{"kind":"buyer","place":"Opoho","notes":"No key"}');
  if r->>'id' = r2->>'id' or (select count(*) from public.leads where notes = 'No key' and client_key is null) <> 2 or r ? 'already_saved' then out := out || 'NO KEY DOES NOT BEHAVE AS BEFORE; '; end if;
  -- an empty key is no key
  r := public.agent_lead_create('{"kind":"buyer","place":"Opoho","notes":"Empty key","client_key":""}');
  if (select client_key from public.leads where id = (r->>'id')::uuid) is not null then out := out || 'AN EMPTY KEY WAS STORED; '; end if;
  -- different keys: two leads
  r := public.agent_lead_create('{"kind":"buyer","place":"Roslyn","notes":"Key A","client_key":"key-aaaaaaaa"}');
  r2 := public.agent_lead_create('{"kind":"buyer","place":"Roslyn","notes":"Key B","client_key":"key-bbbbbbbb"}');
  if r->>'id' = r2->>'id' or (select count(*) from public.leads where notes in ('Key A', 'Key B')) <> 2 then out := out || 'DIFFERENT KEYS DID NOT MAKE TWO LEADS; '; end if;
  -- a key that is not a key is refused, and saves nothing
  n := (select count(*) from public.leads);
  begin perform public.agent_lead_create('{"kind":"buyer","place":"Roslyn","client_key":"bad key; drop"}'); out := out || 'A BAD KEY WAS TAKEN; '; exception when others then null; end;
  begin perform public.agent_lead_create('{"kind":"buyer","place":"Roslyn","client_key":"short"}'); out := out || 'A SHORT KEY WAS TAKEN; '; exception when others then null; end;
  if (select count(*) from public.leads) <> n then out := out || 'A REFUSED KEY SAVED SOMETHING; '; end if;
  -- a refusal keeps nothing under the key: the loose match refused, then the same key with "different" saves
  insert into public.properties (address, stage) values ('5 Weak Road, Kenmure, Dunedin', 'appraisal');
  begin perform public.agent_lead_create('{"kind":"seller","address":"5 Weak Rd, Kenmure, Dunedin","client_key":"key-loose-0001"}'); out := out || 'THE LOOSE MATCH WAS NOT REFUSED; ';
  exception when others then if sqlerrm not like '%looks like one on record%' then out := out || 'LOOSE MATCH: ' || sqlerrm || '; '; end if; end;
  if exists (select 1 from public.leads where client_key = 'key-loose-0001') then out := out || 'A REFUSAL KEPT THE KEY; '; end if;
  r := public.agent_lead_create('{"kind":"seller","address":"5 Weak Rd, Kenmure, Dunedin","different":true,"client_key":"key-loose-0001"}');
  r2 := public.agent_lead_create('{"kind":"seller","address":"5 Weak Rd, Kenmure, Dunedin","different":true,"client_key":"key-loose-0001"}');
  if r->>'id' <> r2->>'id' or (r2->>'already_saved') <> 'true' or (select count(*) from public.properties where address = '5 Weak Rd, Kenmure, Dunedin') <> 1 then out := out || 'THE DIFFERENT-PROPERTY REPEAT MADE A SECOND RECORD; '; end if;
  -- at a property file's address: the repeat says file, as the first did
  r := public.agent_lead_create('{"kind":"seller","address":"5 Weak Road, Kenmure, Dunedin","client_key":"key-file-00001"}');
  r2 := public.agent_lead_create('{"kind":"seller","address":"5 Weak Road, Kenmure, Dunedin","client_key":"key-file-00001"}');
  if (r->>'file') <> 'true' or (r2->>'file') <> 'true' or r2->>'id' <> r->>'id' then out := out || 'THE FILE MARK DIFFERS ON A REPEAT; '; end if;
  -- the unique index holds whatever writes it
  begin update public.leads set client_key = 'key-aaaaaaaa' where notes = 'Key B'; out := out || 'TWO LEADS TOOK ONE KEY; '; exception when unique_violation then null; end;

  -- signed records untouched
  select count(*), md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig1, sigsha1 from public.signatures;
  select md5(pg_get_functiondef('public.guard_signed_agreement()'::regprocedure)) into g1;
  out := out || 'guard ' || left(g1, 8) || '; ';
  if sig1 <> sig0 or sigsha1 <> sigsha or g1 <> g0 then out := out || 'A SIGNED RECORD OR GUARD CHANGED; '; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
