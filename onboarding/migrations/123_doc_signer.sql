-- 123: Doc signer, parts B1 and B2 (Tim, 30 December 2026: "the tab should just be called doc signer ... the portal does both. remove the requirement for a solicitors ok").
-- B1: a sale and purchase agreement for any address, listed with Tim or not, on the offers engine as it is: the same drafts, signing, rounds, seal and lock.
-- B2: any other PDF, signed by one side or two where Tim puts the boxes, on the same signing, rounds, seal and lock.
-- The build note is onboarding/QUICK-LISTING-PLAN.md, part B. NOT applied. Tests: tests/doc-signer-rollback.js, tests/doc-signer-race.js and tests/doc-signer-run.js.
-- Undo: 123_doc_signer_undo.sql. Needs nothing from 121 or 122.
--
-- Two new columns, both empty on every row there is, and one new table (doc_forms, B2: where the boxes go on a form used before):
--   property_offers.doc    null: an ordinary offer, exactly as before. {v: 1, kind: 'sale' | 'any', ...}: made in Doc signer. What belongs to that agreement only:
--                          the sellers' lawyer, who holds the deposit, and the legal description and title it uses; or, for 'any', its name, who signs and the boxes.
--   properties.doc_draft   the same words while he gets one ready and there is no offer yet. It moves to the offer's own doc the moment the offer is added.
-- New: agent_doc_home, agent_doc_read, agent_doc_save, agent_doc_offer, agent_doc_drop (Tim's only); doc_listed, doc_row, doc_owner_kept, doc_print, doc_facts_now (inside only).
-- New triggers, each only ever stricter: a draft of one of these can't be approved, or sent to sign, once the home or the sellers differ from what it was made with.
-- Replaced, checked first: guard_offer (doc is put on once, by agent_doc_offer, and its kind never changes), is_property_party (someone put down as the owner of a home that
--   isn't a property file can't open it by signing in: only takes access away), timeline_signs (an agreement made here for a home not listed with him isn't a listing's first offer).
-- B2 adds: agent_doc_start, agent_doc_places, agent_doc_leave, agent_doc_release, agent_doc_present (Tim's only), the doc_ functions they use (inside only) and offer_sign_doc (the offer-sign function's); doc_any_final, a trigger that makes
--   'any' final when the last round is locked; and a branch in eighteen shared functions for 'any' alone (section 6), each guarded by a print of the text it was written against.
-- Stricter, not looser: a draft, an approval or a signing of 'any' is made only by agent_doc_release and agent_doc_present, so none of a sale's own functions can be used on one.
set local lock_timeout = '5s';
do $x$ begin
  if md5((select prosrc from pg_proc where oid = 'public.guard_offer()'::regprocedure)) <> 'e7712193d88c156648eb376c65f671be' then raise exception 'guard_offer has changed since 123 was written. Bring its new lines in first'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.is_property_party(uuid)'::regprocedure)) <> '62dbf513444b28f5c14bc17d0564f948' then raise exception 'is_property_party has changed since 123 was written. Bring its new lines in first'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.timeline_signs(uuid)'::regprocedure)) <> '714cd63c557dc5d0513b7763b294eb46' then raise exception 'timeline_signs has changed since 123 was written. Bring its new lines in first'; end if;
  -- these do the work, so their rules stay in one place
  if md5((select prosrc from pg_proc where oid = 'public.agent_offer_add(uuid,jsonb)'::regprocedure)) <> '9137e2cd3c51239c2872eed6ee81e67b' then raise exception 'agent_offer_add has changed since 123 was written. Read it again first'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.lead_property_for(text)'::regprocedure)) <> 'b94eeedce8fe0c0cfee38d52504d5b27' then raise exception 'lead_property_for has changed since 123 was written. Read it again first'; end if;
end $x$;
-- and part B2's: read with their comments and spaces left out, for live keeps some of these without the comments the migrations have
do $x$ declare
  P text[][] := array[
    ['guard_offer_signing_chattels()', '814003b5064412946bf1db9f9393a09a'],
    ['offer_sign_do_tap(uuid,text)', '09ddd1d0e2af8ccc1a035ea49f9b75bd'],
    ['offer_sign_do_marks(uuid,text,text)', '8eb5fb28b7175f5432cdebfcdb9c7a1f'],
    ['offer_sign_do_change(uuid,uuid,text,integer,jsonb,uuid,jsonb)', '18c596319c03bfda37b5b0648dab42d0'],
    ['offer_private_hit(uuid,text)', '01732657645fcca2a78276689e214aa6'],
    ['offer_sign_required(uuid,integer)', '3621c45bd12db672fc5ac10104273b44'],
    ['offer_sign_open(text,text,text)', '53bfc517bbaa01c45d7b60a81cb7c8d1'],
    ['offer_sign_state(text,text)', 'ec97881b4de3cdc34d511bb09763e761'],
    ['offer_round_material(uuid)', '02d069ef6f47f5fb411adb35959716fc'],
    ['offer_doc_layers(uuid,integer)', 'b9dd6eba1746d68d454a63250e426232'],
    ['offer_mail_allowed(uuid,text,uuid)', '0dbe89bd26189864b30922a222d1332d'],
    ['person_link_after()', 'c90e3096242a8319eec8385cdd45d359'],
    ['timeline_json(property_timelines)', 'b52165142cbc2d9f9c9e033b59090120'],
    ['timeline_seller_view(property_timelines)', '612d985ffd6de14a3c081a690672d467'],
    ['timeline_fell_clean(property_timelines)', '3284219042ccbd04fd37c67d0d5633f2'],
    ['search_rows()', '5990869cd7e22aa7fb4b66c0357cff6f'],
    ['diary_tags_json(uuid)', 'b897cd1abf77d92aecb25465420a1406'],
    ['property_remove_block(uuid)', '8656403efd5139bda40d98f73dabd2ae'],
    -- not changed: these do the work, or their rules are said again in agent_doc_release and agent_doc_present
    ['agent_signing_release(uuid,text,jsonb,jsonb,integer[])', 'ff31244c88c81128cf2fd63a58199681'],
    ['agent_round_present(uuid,text,jsonb,boolean,text,boolean)', 'a0a5a895cb7941d23164052568291ed9'],
    ['offer_round_lock(uuid,text,text,bigint,jsonb,text)', '7641267f4c643d53b8398970ec588645'],
    ['offer_sign_do_finish(uuid,text,text,text,text)', '9ba917b834e9cd1c573a8cd74e39d7ce'],
    ['offer_sign_places_ok(jsonb,jsonb,integer,boolean)', '774d33776a98eb906b80c879a4bd6a80'],
    ['offer_sign_current(offer_signings)', '0d1e695a073411dd2501883c360f4084'],
    ['offer_stop_signings(uuid,uuid,text,text,text)', 'b996d9daf3625832929999f7d246c7d8']];
  i int;
begin
  for i in 1..array_length(P, 1) loop
    if md5((select regexp_replace(regexp_replace(prosrc, '--[^\n]*', '', 'g'), '\s+', '', 'g') from pg_proc where oid = ('public.' || P[i][1])::regprocedure)) <> P[i][2] then raise exception '% has changed since 123 was written. Read it again first', P[i][1]; end if;
  end loop;
end $x$;

-- ── 1. The marker ──────────────────────────────────────────────────────────────
alter table public.property_offers add column doc jsonb check (doc is null or (jsonb_typeof(doc) = 'object' and doc->>'v' = '1' and doc->>'kind' in ('sale', 'any') and length(doc::text) <= case doc->>'kind' when 'any' then 250000 else 20000 end) is true);
comment on column public.property_offers.doc is 'Null: an ordinary offer. Else made in Doc signer (123): {v, kind, ...}. Its kind never changes.';
alter table public.properties add column doc_draft jsonb check (doc_draft is null or (jsonb_typeof(doc_draft) = 'object' and doc_draft->>'v' = '1' and doc_draft->>'kind' = 'sale' and length(doc_draft::text) <= 20000) is true);
comment on column public.properties.doc_draft is 'Doc signer (123): an agreement being got ready for this home, before its offer is filled in.';

do $x$ declare d text; a text := E'  if tg_op = ''INSERT'' then\n'; b text := E'  if new.submission is distinct from old.submission and old.submission is not null then'; begin
  d := pg_get_functiondef('public.guard_offer()'::regprocedure);
  if length(d) - length(replace(d, a, '')) <> length(a) or length(d) - length(replace(d, b, '')) <> length(b) then raise exception '123: guard_offer isn''t as expected'; end if;
  d := replace(d, a, a || E'    if new.doc is not null then raise exception ''An agreement is started in Doc signer''; end if;   -- 123\n');
  d := replace(d, b, E'  -- 123: the mark that it was made in Doc signer is put on once, as it is made, and what kind of document it is never changes\n'
    || E'  if new.doc is distinct from old.doc and not (fn and new.doc is not null and case when old.doc is null then coalesce(current_setting(''offers.doc_new'', true), '''') = old.id::text and old.source = ''agent'' else new.doc->>''kind'' = old.doc->>''kind'' end) then raise exception ''That cannot be changed''; end if;\n'
    || E'  if old.doc->>''kind'' = ''any'' and (new.details is distinct from old.details or new.submission is distinct from old.submission) then raise exception ''That cannot be changed''; end if;\n' || b);
  execute d;
end $x$;

-- ── 2. A home that isn't a property file is Tim's alone ────────────────────────
create or replace function public.is_property_party(pid uuid) returns boolean language sql stable security definer set search_path = public as $$
  -- 123: a home that is only on record (a lead's, or one made in Doc signer) isn't opened by an owner's sign-in. It is once work starts on it as a property file
  select auth.uid() is not null and not exists (select 1 from public.properties h where h.id = pid and h.profile_only) and (
    exists (select 1 from public.property_people pp where pp.property_id = pid and pp.role <> 'former' and (pp.user_id = auth.uid() or (pp.email <> '' and lower(pp.email) = lower(coalesce(auth.jwt()->>'email','')))))
    or exists (select 1 from public.agreements a where a.property_id = pid and a.status not in ('ended','cancelled') and public.is_party(a.id))
    or exists (select 1 from public.prelistings pl join public.properties p on p.id = pl.property_id where pl.property_id = pid and pl.status <> 'closed'
               and pl.created_at >= coalesce(p.cycle_at, '-infinity'::timestamptz)
               and (pl.user_id = auth.uid() or lower(pl.contact_email) = lower(coalesce(auth.jwt()->>'email','')))));
$$;

-- ── 3. Inside only ─────────────────────────────────────────────────────────────
-- listed with Tim: an agency agreement countersigned, in this round of owners
create function public.doc_listed(p_property uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.agreements a join public.properties p on p.id = a.property_id where a.property_id = p_property and a.status = 'countersigned' and a.created_at >= coalesce(p.cycle_at, '-infinity'::timestamptz))
$$;
do $x$ declare d text; a text := 'where o.property_id = p_property and not coalesce(o.suspected_spam, false) and'; begin
  d := pg_get_functiondef('public.timeline_signs(uuid)'::regprocedure);
  if length(d) - length(replace(d, a, '')) <> length(a) then raise exception '123: timeline_signs isn''t as expected'; end if;
  execute replace(d, a, 'where o.property_id = p_property and not coalesce(o.suspected_spam, false) and (o.doc is null or (o.doc->>''kind'' = ''sale'' and public.doc_listed(p_property))) and');
end $x$;
-- the boxes of Home and sellers, as they stand. p_offer null: the one being got ready
create function public.doc_facts_now(p_property uuid, p_offer uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('address', h.address, 'legal', coalesce(d.doc->>'legal', h.legal_description, ''), 'title', coalesce(d.doc->>'title', h.title_ref, ''), 'lawyer', coalesce(d.doc->'lawyer', '{}'::jsonb), 'holder', coalesce(d.doc->>'holder', ''),
    'sellers', (select coalesce(jsonb_agg(jsonb_build_object('id', pp.id, 'name', pp.legal_name, 'email', pp.email) order by pp.position, pp.legal_name, pp.id), '[]'::jsonb) from public.property_people pp where pp.property_id = h.id and coalesce(pp.role, 'owner') = 'owner'))
  from public.properties h cross join lateral (select coalesce(case when p_offer is null then h.doc_draft else (select o.doc from public.property_offers o where o.id = p_offer and o.property_id = h.id) end, '{}'::jsonb) doc) d
  where h.id = p_property
$$;
-- a print of what goes on the paper from that page: a draft carries the print it was made with
create function public.doc_print(p_property uuid, p_offer uuid) returns text language sql stable security definer set search_path = public as $$
  select md5(jsonb_build_array(f->'address', f->'legal', f->'title', f->'lawyer', f->'holder', (select coalesce(jsonb_agg(btrim(s->>'name') order by n), '[]'::jsonb) from jsonb_array_elements(f->'sellers') with ordinality t(s, n)))::text)
  from (select public.doc_facts_now(p_property, p_offer) f) q
$$;
-- an owner on a home that is a property file: 'on' is on file, so they are taken off on that page and never here. 'held': something signed or live hangs on them as well (they sign in,
-- the home is listed, an agency agreement or an invitation has gone out), so their name and email are put right there too. Null: the home is only on record, or they were typed here since
create function public.doc_owner_kept(p_person uuid) returns text language sql stable security definer set search_path = public as $$
  select case when h.profile_only then null
    when p.source = 'doc' and p.user_id is null and not exists (select 1 from public.agreements a where a.property_id = h.id and a.created_at >= p.created_at)
      and not exists (select 1 from public.offer_signers x where x.person_id = p.id) and not exists (select 1 from public.first_visit_people x where x.property_person_id = p.id) then null
    when p.user_id is not null or public.doc_listed(h.id)
      or exists (select 1 from public.agreements a where a.property_id = h.id and a.status in ('sent', 'parked', 'signed') and a.created_at >= coalesce(h.cycle_at, '-infinity'::timestamptz))
      or exists (select 1 from public.prelistings l where l.property_id = h.id and l.status <> 'closed' and l.invited_at is not null and l.created_at >= coalesce(h.cycle_at, '-infinity'::timestamptz)) then 'held'
    else 'on' end
  from public.property_people p join public.properties h on h.id = p.property_id where p.id = p_person and coalesce(p.role, 'owner') = 'owner' $$;
create function public.doc_row(p_property uuid, p_offer uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('property_id', h.id, 'offer_id', p_offer, 'profile_only', h.profile_only, 'listed', public.doc_listed(h.id),
    -- the address can be put right here only where nothing else hangs on it
    'readdress', h.profile_only and not exists (select 1 from public.leads l where l.property_id = h.id),
    'sent', p_offer is not null and exists (select 1 from public.offer_signings s where s.offer_id = p_offer and s.status not in ('cancelled', 'withdrawn')),
    'agreed', p_offer is not null and exists (select 1 from public.offer_agreements a where a.offer_id = p_offer),
    'kept', (select coalesce(jsonb_object_agg(q.id, q.k), '{}'::jsonb) from (select pp.id, public.doc_owner_kept(pp.id) k from public.property_people pp where pp.property_id = h.id) q where q.k is not null),
    'now', public.doc_facts_now(h.id, p_offer), 'print', public.doc_print(h.id, p_offer))
  from public.properties h where h.id = p_property
$$;
-- a draft goes no further once the home or the sellers have changed under it (the offer's own details are already checked so, 021)
create function public.guard_doc_facts() returns trigger language plpgsql security definer set search_path = public as $$
declare d public.offer_drafts; o public.property_offers;
begin
  if tg_table_name = 'offer_drafts' then select * into o from public.property_offers where id = new.offer_id;
  else select * into d from public.offer_drafts where id = new.draft_id; select * into o from public.property_offers where id = d.offer_id; end if;
  -- any other document is made ready and sent by its own functions alone (B2)
  if o.doc->>'kind' = 'any' and coalesce(current_setting('offers.doc_any', true), '') <> o.id::text then raise exception 'This one is sent from its own page in Doc signer'; end if;
  if tg_table_name = 'offer_drafts' then return new; end if;
  if tg_table_name = 'offer_signings' then if new.round_no <> 1 then return new; end if; end if;
  if o.doc->>'kind' = 'sale' and (d.edits#>>'{items,doc_print}') is distinct from public.doc_print(o.property_id, o.id) then raise exception 'The home or the sellers have changed since this draft. Make it again first'; end if;
  return new;
end $$;
create trigger guard_doc_facts before insert on public.offer_draft_approvals for each row execute function public.guard_doc_facts();
create trigger guard_doc_facts before insert on public.offer_signings for each row execute function public.guard_doc_facts();
create trigger guard_doc_facts before insert on public.offer_drafts for each row execute function public.guard_doc_facts();

-- ── 4. Tim's side ──────────────────────────────────────────────────────────────
-- the home: the one on file, or the one at this address, else a new one that is only on record. No lead, no timeline, nothing sent. Tapping twice starts one.
-- p_any: it is for another document, so no agreement is got ready on it
create function public.agent_doc_home(p_property uuid, p_address text, p_any boolean default false) returns jsonb language plpgsql security definer set search_path = public as $$
declare me text := public.offer_agent(); pid uuid := p_property; mk boolean := false; h public.properties;
begin
  if pid is null then
    if length(public.lead_addr(p_address)) < 5 then raise exception 'Type the address first'; end if;
    select property_id, made into pid, mk from public.lead_property_for(p_address);
  end if;
  select * into h from public.properties where id = pid for update;
  if h.id is null then raise exception 'No such property'; end if;
  if public.property_is_removed(h.id) then raise exception 'That address is a property file in Removed. Put it back first'; end if;
  if p_any is not true and h.doc_draft is null then update public.properties set doc_draft = jsonb_build_object('v', 1, 'kind', 'sale', 'by', me, 'at', now()) where id = pid; end if;
  return public.doc_row(pid, null) || jsonb_build_object('made', mk);
end $$;
create function public.agent_doc_read(p_property uuid, p_offer uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.offer_agent();
  if p_offer is null and not exists (select 1 from public.properties where id = p_property and doc_draft is not null)
    or p_offer is not null and not exists (select 1 from public.property_offers where id = p_offer and property_id = p_property and doc is not null) then return null; end if;
  return public.doc_row(p_property, p_offer);
end $$;
-- Home and sellers, a box at a time as he leaves each. p: what he changed; p_was: what each was when he started. If something else changed one meanwhile, nothing
-- is saved and he is asked which to keep, as everywhere else (113)
create function public.agent_doc_save(p_property uuid, p_offer uuid, p jsonb, p_was jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare me text := public.offer_agent(); o public.property_offers; h public.properties; cur jsonb; st jsonb := '{}'; k text; d jsonb; s jsonb; n int := 0; ids uuid[] := '{}'; sid uuid; nm text; em text; w public.property_people; kp text;
begin
  if jsonb_typeof(p) is distinct from 'object' or p = '{}'::jsonb or jsonb_typeof(p_was) is distinct from 'object' or length(p::text) > 20000 then raise exception 'Nothing to save'; end if;
  -- the offer first, then the home: the order everything else takes them in
  if p_offer is not null then
    select * into o from public.property_offers where id = p_offer for update;
    if o.id is null or o.property_id is distinct from p_property or o.doc->>'kind' is distinct from 'sale' then raise exception 'No such agreement'; end if;
  end if;
  select * into h from public.properties where id = p_property for update;
  if h.id is null then raise exception 'No such property'; end if;
  if public.property_is_removed(h.id) then raise exception 'That address is a property file in Removed. Put it back first'; end if;
  d := case when p_offer is null then h.doc_draft else o.doc end; if d is null then raise exception 'No such agreement'; end if;
  cur := public.doc_facts_now(h.id, p_offer);
  -- gone to be signed: nothing on the paper changes. A seller's email isn't on it, and is where their own link goes, so that can still be put in until it is agreed
  if p_offer is not null and (exists (select 1 from public.offer_agreements x where x.offer_id = o.id) or (public.doc_row(h.id, o.id)->>'sent')::boolean and not (p - 'sellers' = '{}'::jsonb and jsonb_typeof(p->'sellers') = 'array'
      and (select jsonb_agg(jsonb_build_array(t.x->>'id', t.x->>'name') order by t.n) from jsonb_array_elements(p->'sellers') with ordinality t(x, n))
        is not distinct from (select jsonb_agg(jsonb_build_array(t.x->>'id', t.x->>'name') order by t.n) from jsonb_array_elements(cur->'sellers') with ordinality t(x, n)))) then
    raise exception 'This has gone to be signed, so the home and the sellers can''t change'; end if;
  for k in select jsonb_object_keys(p) loop
    if not cur ? k then raise exception 'Nothing to save'; end if;
    if cur->k is distinct from p_was->k and cur->k is distinct from p->k then st := st || jsonb_build_object(k, cur->k); end if;
  end loop;
  if st <> '{}'::jsonb then return jsonb_build_object('ok', false, 'stale', st); end if;

  if p ? 'address' and public.lead_addr(p->>'address') <> public.lead_addr(h.address) then
    nm := public.lead_addr(p->>'address');
    if not h.profile_only or exists (select 1 from public.leads l where l.property_id = h.id) then raise exception 'The address of a home on file is changed on its own page'; end if;
    if length(nm) < 5 or length(nm) > 300 then raise exception 'Type the address first'; end if;
    perform pg_advisory_xact_lock(hashtext('lw1-address:' || lower(nm)));
    if exists (select 1 from public.properties x where x.id <> h.id and lower(public.lead_addr(x.address)) = lower(nm)) then raise exception 'That address is already on file. Start again and choose it'; end if;
    update public.properties set address = nm where id = h.id;
  end if;
  foreach k in array array['legal', 'title'] loop
    continue when not p ? k;
    nm := coalesce(public.offer_txt(p, k, case k when 'legal' then 1000 else 200 end, false, case k when 'legal' then 'the legal description' else 'the title' end), '');
    d := d || jsonb_build_object(k, nm);
    -- the home's own fact too, as his own entry on its profile. Emptied here, the home keeps what it had
    if nm <> '' and nm <> btrim(coalesce(case k when 'legal' then h.legal_description else h.title_ref end, '')) then perform public.agent_profile_set(h.id, case k when 'legal' then 'legal_description' else 'title_ref' end, to_jsonb(nm)); end if;
  end loop;
  if p ? 'lawyer' then
    if jsonb_typeof(p->'lawyer') is distinct from 'object' then raise exception 'Please check the sellers'' lawyer'; end if;
    s := jsonb_strip_nulls(jsonb_build_object('firm', public.offer_txt(p->'lawyer', 'firm', 200, false, 'the firm'), 'person', public.offer_txt(p->'lawyer', 'person', 200, false, 'the lawyer''s name'),
      'email', lower(public.offer_txt(p->'lawyer', 'email', 254, false, 'the lawyer''s email')), 'phone', public.offer_txt(p->'lawyer', 'phone', 40, false, 'the lawyer''s phone')));
    if not public.offer_email_ok(s->>'email') then raise exception 'Please check the lawyer''s email'; end if;
    d := case when s = '{}'::jsonb then d - 'lawyer' else d || jsonb_build_object('lawyer', s) end;
  end if;
  if p ? 'holder' then
    if coalesce(p->>'holder', '') not in ('', 'nzret', 'vendor_lawyer') then raise exception 'Choose who holds the deposit'; end if;
    d := case when coalesce(p->>'holder', '') = '' then d - 'holder' else d || jsonb_build_object('holder', p->>'holder') end;
  end if;
  if p ? 'sellers' then
    if jsonb_typeof(p->'sellers') is distinct from 'array' then raise exception 'Please check the sellers'; end if;
    if jsonb_array_length(p->'sellers') > 12 then raise exception 'Up to 12 sellers'; end if;
    for s in select * from jsonb_array_elements(p->'sellers') loop
      if jsonb_typeof(s) <> 'object' or coalesce(s->>'id', '') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then raise exception 'Please check the sellers'; end if;
      sid := (s->>'id')::uuid; if sid = any (ids) then raise exception 'Please check the sellers'; end if;
      nm := coalesce(regexp_replace(public.offer_txt(s, 'name', 200, false, 'the seller''s name'), '\s+', ' ', 'g'), ''); em := coalesce(public.offer_txt(s, 'email', 254, false, 'the seller''s email'), '');
      select * into w from public.property_people where id = sid;
      if w.id is not null and w.property_id is distinct from h.id then raise exception 'Please check the sellers'; end if;
      if w.id is null and nm = '' and em = '' then continue; end if;   -- a row not filled in yet
      if nm = '' and w.legal_name <> '' then raise exception 'Type the seller''s full legal name, or take them off'; end if;
      if not public.offer_email_ok(nullif(em, '')) then raise exception 'Please check %''s email', coalesce(nullif(nm, ''), 'the seller'); end if;
      n := n + 1; ids := ids || sid;
      kp := public.doc_owner_kept(sid);
      if kp = 'held' and ((w.legal_name <> '' and w.legal_name <> nm) or (w.email <> '' and lower(w.email) <> lower(em))) then raise exception 'Something signed or sent hangs on %, so their name and email are changed on the property file', w.legal_name; end if;
      if w.id is null then insert into public.property_people (id, property_id, position, legal_name, email, role, source, name_from) values (sid, h.id, n, nm, em, 'owner', 'doc', 'agent');
      elsif (w.legal_name, w.email, w.position, w.role) is distinct from (nm, em, n, 'owner') then
        update public.property_people set legal_name = nm, email = em, position = n, role = 'owner', name_from = case when legal_name is distinct from nm then 'agent' else name_from end where id = sid; end if;
    end loop;
    if n = 0 then raise exception 'Type the seller''s full legal name'; end if;
    select string_agg(q.legal_name, ' and ' order by q.position) into nm from public.property_people q where q.property_id = h.id and q.role = 'owner' and not q.id = any (ids) and public.doc_owner_kept(q.id) is not null;
    if nm is not null then raise exception '% is an owner on file, so they are taken off on the property file', nm; end if;
    -- taken off: one typed here by mistake goes. On a home that is only on record, one who was already there is kept as a past owner
    delete from public.property_people q where q.property_id = h.id and q.role = 'owner' and q.source = 'doc' and not q.id = any (ids) and q.user_id is null
      and not exists (select 1 from public.offer_signers x where x.person_id = q.id) and not exists (select 1 from public.first_visit_people x where x.property_person_id = q.id);
    update public.property_people set role = 'former' where property_id = h.id and role = 'owner' and not id = any (ids);
  end if;

  if p_offer is null then update public.properties set doc_draft = d where id = h.id and doc_draft is distinct from d;
  else
    perform set_config('offers.fn', 'on', true);
    update public.property_offers set doc = d where id = o.id and doc is distinct from d;
    if public.doc_facts_now(h.id, o.id) is distinct from cur then
      insert into public.offer_events (property_id, offer_id, actor, kind, detail) values (h.id, o.id, me, 'doc_changed', jsonb_build_object('before', cur, 'after', public.doc_facts_now(h.id, o.id))); end if;
    perform set_config('offers.fn', '', true);
  end if;
  return jsonb_build_object('ok', true) || public.doc_row(h.id, p_offer);
end $$;
-- the offer he fills in: added as any offer Tim fills in, with this home's words moved onto it. p_key: one tap, one offer
create function public.agent_doc_offer(p_property uuid, p_offer jsonb, p_key uuid) returns uuid language plpgsql security definer set search_path = public as $$
declare me text := public.offer_agent(); h public.properties; f jsonb; oid uuid;
begin
  if p_key is null then raise exception 'Nothing was sent'; end if;
  select * into h from public.properties where id = p_property for update;
  if h.id is null then raise exception 'No such property'; end if;
  select id into oid from public.property_offers where property_id = h.id and doc->>'key' = p_key::text; if oid is not null then return oid; end if;
  if h.doc_draft is null then raise exception 'Start this one in Doc signer first'; end if;
  if public.property_is_removed(h.id) then raise exception 'That address is a property file in Removed. Put it back first'; end if;
  f := public.doc_facts_now(h.id, null);
  oid := public.agent_offer_add(h.id, p_offer);
  perform set_config('offers.fn', 'on', true); perform set_config('offers.doc_new', oid::text, true);
  update public.property_offers set doc = h.doc_draft || jsonb_build_object('legal', f->>'legal', 'title', f->>'title', 'key', p_key) where id = oid;
  perform set_config('offers.doc_new', '', true); perform set_config('offers.fn', '', true);
  update public.properties set doc_draft = null where id = h.id;
  return oid;
end $$;
-- one got ready and not wanted: off the list. The home and its people stay on record
create function public.agent_doc_drop(p_property uuid) returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.offer_agent();
  update public.properties set doc_draft = null where id = p_property and doc_draft is not null;
end $$;

-- ── 5. Any other document (part B2) ────────────────────────────────────────────
-- It is a row of property_offers like the rest, so its rounds, links, codes, seals and history are the ones there are. In here the side that signs first is 'purchaser'
-- and the side that signs after is 'vendor', as every round is kept; nobody is shown those words, and nobody who signs is written down as an owner or a buyer.
-- doc: {v: 1, kind: 'any', key, name, blank_id, print, remember, sides: [[{id, name, email}], ...], boxes: [{id, who, kind, page, x, y, w, h}], by, at, next: {name, sides, boxes}}
-- next: what he has changed while it is out to be signed. Nobody who signs, and nothing that is sealed, sees it: name, sides and boxes stay as they went out until it is sent again
-- (agent_doc_release, agent_doc_present), when next takes their place. He can let it go (agent_doc_leave), and it goes once the round he was changing is signed and locked.
create function public.doc_any(p_offer uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.property_offers where id = p_offer and doc->>'kind' = 'any') $$;
-- what a signer's page and the locked copy are told, beside what they always were: nothing at all for a sale
create function public.doc_any_json(p_offer uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_build_object('doc', doc->>'name', 'doc_sides', jsonb_array_length(doc->'sides')) from public.property_offers where id = p_offer and doc->>'kind' = 'any'), '{}'::jsonb) $$;
-- its name for Tim's own notices about a signer's link (a request to stop, a change asked for): the offer-sign function's alone, as the other offer_sign_ ones
create function public.offer_sign_doc(p_token text) returns text language sql stable security definer set search_path = public as $$
  select o.doc->>'name' from public.offer_signers s join public.offer_signings g on g.id = s.signing_id join public.property_offers o on o.id = g.offer_id where s.id = (public.offer_sign_find(p_token)).id and o.doc->>'kind' = 'any' $$;
-- does this person's drawing need initials? Always, except on any other document with no box for them (or once theirs is drawn again: the two are kept together)
create function public.doc_init_needed(p_signing uuid, p_signer uuid) returns boolean language sql stable security definer set search_path = public as $$
  select not public.doc_any(g.offer_id) or exists (select 1 from public.offer_sign_taps t where t.signer_id = s.id) or exists (select 1 from public.offer_sign_redraws r where r.signer_id = s.id)
    or exists (select 1 from (select e from jsonb_array_elements(g.places) e union all select e from public.offer_sign_reviews_live r, jsonb_array_elements(r.places) e where r.signing_id = g.id) z where (e->>'signer')::int = s.position and e->>'kind' = 'initial')
  from public.offer_signings g join public.offer_signers s on s.signing_id = g.id where g.id = p_signing and s.id = p_signer $$;
create function public.doc_place_initials(p_signing uuid, p_place text) returns boolean language sql stable security definer set search_path = public as $$
  select not public.doc_any(g.offer_id) or not exists (select 1 from jsonb_array_elements(g.places) e where e->>'id' = p_place and e->>'kind' = 'signature') from public.offer_signings g where g.id = p_signing $$;
-- a date box is filled with the day its person finished signing, New Zealand time. A sale has no such box: what comes in goes out, untouched
create function public.doc_dated(p_signing uuid, p_places jsonb) returns jsonb language sql stable security definer set search_path = public as $$
  select case when not exists (select 1 from jsonb_array_elements(p_places) e where e->>'kind' = 'date') then p_places else
    (select jsonb_agg(case when e->>'kind' = 'date' and s.finished_at is not null then e || jsonb_build_object('kind', 'name', 'name', to_char(s.finished_at at time zone 'Pacific/Auckland', 'FMDD FMMonth YYYY'),
        'y', round((e->>'y')::numeric + greatest(0, ((e->>'h')::numeric - 11) / 2), 1)) else e end order by n)
      from jsonb_array_elements(p_places) with ordinality t(e, n) left join public.offer_signers s on s.signing_id = p_signing and s.position = (e->>'signer')::int) end $$;
create function public.doc_date_taps(p_signing uuid, p_at boolean) returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('place_id', e->>'id', 'signer', s.position) || case when p_at then jsonb_build_object('at', s.finished_at) else '{}'::jsonb end order by n), '[]'::jsonb)
  from public.offer_signings g cross join lateral jsonb_array_elements(g.places) with ordinality t(e, n) join public.offer_signers s on s.signing_id = g.id and s.position = (e->>'signer')::int
  where g.id = p_signing and e->>'kind' = 'date' and s.finished_at is not null $$;
-- out to be signed: a signing nobody has replaced or stopped, whose round isn't locked yet
create function public.doc_out(p_offer uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.offer_signings g where g.offer_id = p_offer and g.status in ('ready', 'signing', 'held', 'complete') and not exists (select 1 from public.offer_rounds r where r.signing_id = g.id)) $$;
-- the document as he has it now: what he has changed since it went out, over what went out
create function public.doc_as_changed(p_doc jsonb) returns jsonb language sql immutable set search_path = public as $$ select (p_doc - 'next') || coalesce(p_doc->'next', '{}'::jsonb) $$;
-- a round is being sealed. What he changed while it was out and hadn't sent stays for whoever hasn't signed yet, and so does every email put right; what somebody has signed is as
-- they signed it. Another name on their row is somebody else, so the address typed with it is never used for them. left: some of it couldn't stay, so his page says so, until he sends the next round if there is one
create function public.doc_settled(p_doc jsonb, p_offer uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare n jsonb := p_doc->'next'; live jsonb := p_doc - 'next'; c int := jsonb_array_length(p_doc->'sides'); sides jsonb := '[]'; one jsonb; boxes jsonb; mine text[] := '{}'; i int;
begin
  if n is null then return p_doc; end if;
  for i in 0..c - 1 loop
    if n->'sides'->i is null or exists (select 1 from public.offer_rounds r where r.offer_id = p_offer and r.side = case i when 0 then 'purchaser' else 'vendor' end) then
      select jsonb_agg(t.x || jsonb_build_object('email', coalesce((select y->>'email' from jsonb_array_elements(n->'sides') s, jsonb_array_elements(s) y where y->>'id' = t.x->>'id' and y->'name' = t.x->'name'), t.x->>'email')) order by t.k) into one
        from jsonb_array_elements(live->'sides'->i) with ordinality t(x, k);
      mine := mine || array(select x->>'id' from jsonb_array_elements(one) x);
    else one := n->'sides'->i; end if;
    sides := sides || jsonb_build_array(one);
  end loop;
  -- nobody is on both sides: if he had swapped them round, it is as it went out
  if (select count(*) <> count(distinct x->>'id') from jsonb_array_elements(sides) s, jsonb_array_elements(s) x) then return live || '{"left":true}'; end if;
  select coalesce(jsonb_agg(q.b order by q.k), '[]'::jsonb) into boxes from (
    select t.b, coalesce((select w.k from jsonb_array_elements(n->'boxes') with ordinality w(b, k) where w.b->>'id' = t.b->>'id'), 1000 + t.k) k from jsonb_array_elements(live->'boxes') with ordinality t(b, k) where t.b->>'who' = any (mine)
    union all select t.b, t.k from jsonb_array_elements(n->'boxes') with ordinality t(b, k) where not t.b->>'who' = any (mine) and not exists (select 1 from jsonb_array_elements(live->'boxes') w where w->>'id' = t.b->>'id' and w->>'who' = any (mine)) and exists (select 1 from jsonb_array_elements(sides) s, jsonb_array_elements(s) x where x->>'id' = t.b->>'who')) q;
  live := live || jsonb_build_object('sides', sides, 'boxes', boxes);
  return live || case when live->'name' = n->'name' and sides = n->'sides' and boxes = n->'boxes' then '{}'::jsonb else '{"left":true}'::jsonb end;
end $$;
-- the people who signed each round are that side's people here, in the same order: nothing goes on, and nothing is final, if they aren't
create function public.doc_signed_as(p_doc jsonb, p_offer uuid) returns boolean language sql stable security definer set search_path = public as $$
  select not exists (select 1 from public.offer_rounds r where r.offer_id = p_offer and (select jsonb_agg(s.name order by s.position) from public.offer_signers s where s.signing_id = r.signing_id)
    is distinct from (select jsonb_agg(t.x->>'name' order by t.n) from jsonb_array_elements(p_doc->'sides'->case r.side when 'vendor' then 1 else 0 end) with ordinality t(x, n))) $$;
-- the boxes of one side as places to sign. A signature box is what counts as signing; the date goes with it
create function public.doc_places(p_doc jsonb, p_side text) returns jsonb language sql immutable set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', case b->>'kind' when 'signature' then 'sig' when 'initial' then 'init' else 'date' end || ':' || (b->>'id') || ':s' || w.n, 'signer', w.n, 'kind', b->>'kind', 'why', case when b->>'kind' = 'initial' then 'ack' else 'block' end,
      'ref', b->>'id', 'page', b->'page', 'x', b->'x', 'y', b->'y', 'w', b->'w', 'h', b->'h', 'label', case b->>'kind' when 'signature' then 'Sign here' when 'initial' then 'Initial here' else 'The date you sign' end)
    order by (b->>'page')::int, (b->>'y')::numeric desc, (b->>'x')::numeric, b->>'id'), '[]'::jsonb)
  from jsonb_array_elements(p_doc->'boxes') b join lateral (select t.n::int n from jsonb_array_elements(p_doc->'sides'->case when p_side = 'vendor' then 1 else 0 end) with ordinality t(x, n) where t.x->>'id' = b->>'who') w on true $$;
-- who on this side has to sign again: a change since they last signed took their signature, or its date, off the working copy
create function public.doc_due(p_document uuid, p_side text) returns setof int language sql stable security definer set search_path = public as $$
  select distinct (l->>'signer')::int from public.offer_rounds r, jsonb_array_elements(r.lifted) l where r.document_id = p_document and l->>'side' = p_side and l->>'why' = 'block'
    and not exists (select 1 from public.offer_rounds r2 join public.offer_signings g on g.id = r2.signing_id, jsonb_array_elements(g.places) e
      where r2.document_id = p_document and r2.side = p_side and r2.doc_round > r.doc_round and e->>'signer' = l->>'signer' and e->>'kind' = 'signature' and e->>'why' = 'block') $$;
create function public.doc_sides_clean(p jsonb) returns jsonb language plpgsql immutable set search_path = public as $$
declare s jsonb; x jsonb; one jsonb; out_ jsonb := '[]'; ids text[] := '{}'; nm text; em text;
begin
  if jsonb_typeof(p) is distinct from 'array' or jsonb_array_length(p) not between 1 and 2 then raise exception 'Say who signs'; end if;
  for s in select * from jsonb_array_elements(p) loop
    if jsonb_typeof(s) <> 'array' or jsonb_array_length(s) not between 1 and 12 then raise exception 'Say who signs'; end if;
    one := '[]';
    for x in select * from jsonb_array_elements(s) loop
      if jsonb_typeof(x) <> 'object' or coalesce(x->>'id', '') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' or x->>'id' = any (ids) then raise exception 'Please check who signs'; end if;
      nm := regexp_replace(public.offer_txt(x, 'name', 200, true, 'the name of each person who signs'), '\s+', ' ', 'g'); em := coalesce(lower(public.offer_txt(x, 'email', 254, false, 'their email')), '');
      if not public.offer_email_ok(nullif(em, '')) then raise exception 'Please check %''s email', nm; end if;
      ids := ids || (x->>'id'); one := one || jsonb_build_array(jsonb_build_object('id', x->>'id', 'name', nm, 'email', em));
    end loop;
    out_ := out_ || jsonb_build_array(one);
  end loop;
  return out_;
end $$;
-- the boxes, each on a page of the document and tied to somebody who signs. One tied to nobody any more goes
create function public.doc_boxes_clean(p jsonb, p_sides jsonb, p_sizes jsonb) returns jsonb language plpgsql immutable set search_path = public as $$
declare b jsonb; out_ jsonb := '[]'; ids text[] := '{}'; pw numeric; ph numeric; k text;
begin
  if jsonb_typeof(p) is distinct from 'array' or jsonb_array_length(p) > 300 then raise exception 'Please check the boxes'; end if;
  for b in select * from jsonb_array_elements(p) loop
    k := b->>'kind';
    if jsonb_typeof(b) <> 'object' or coalesce(b->>'id', '') !~ '^[a-z0-9]{6,20}$' or b->>'id' = any (ids) or coalesce(k, '') not in ('signature', 'initial', 'date') or not public.offer_num_ok(b->'page', 1, jsonb_array_length(p_sizes)) or (b->>'page')::numeric % 1 <> 0 then raise exception 'Please check the boxes'; end if;
    pw := (p_sizes->((b->>'page')::int - 1)->>0)::numeric; ph := (p_sizes->((b->>'page')::int - 1)->>1)::numeric;
    if not (public.offer_num_ok(b->'x', 0, pw) and public.offer_num_ok(b->'y', 0, ph) and public.offer_num_ok(b->'w', case k when 'date' then 80 when 'signature' then 40 else 14 end, pw) and public.offer_num_ok(b->'h', case k when 'initial' then 10 else 12 end, ph))
      or (b->>'x')::numeric + (b->>'w')::numeric > pw + 1 or (b->>'y')::numeric + (b->>'h')::numeric > ph + 1 then raise exception 'A box is too small or off the page'; end if;
    ids := ids || (b->>'id');
    continue when not exists (select 1 from jsonb_array_elements(p_sides) s, jsonb_array_elements(s) x where x->>'id' = b->>'who');
    out_ := out_ || jsonb_build_array(jsonb_build_object('id', b->>'id', 'who', b->>'who', 'kind', k, 'page', (b->>'page')::int, 'x', round((b->>'x')::numeric, 1), 'y', round((b->>'y')::numeric, 1), 'w', round((b->>'w')::numeric, 1), 'h', round((b->>'h')::numeric, 1)));
  end loop;
  return out_;
end $$;
-- a signing of one: the rows a sale's release and presentation make, with the people and the boxes from here (o.doc: as he has it now, before it is kept). The same thing asked for twice is the one there is; anything
-- else while one is out replaces it, once Tim has said so if somebody has begun. Called by agent_doc_release and agent_doc_present, under the offer's lock
create function public.doc_signing_put(o public.property_offers, p_draft uuid, p_method text, p_pages jsonb, p_places jsonb, p_round int, p_side text, p_document uuid, p_base uuid, p_changes boolean, p_again boolean, p_event jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me text := public.offer_agent(); d public.offer_drafts; ppl jsonb := o.doc->'sides'->case when p_side = 'vendor' then 1 else 0 end; ex public.offer_signings; sid uuid; who text; x jsonb; i int := 0; n int := jsonb_array_length(o.doc->'sides'->case when p_side = 'vendor' then 1 else 0 end);
begin
  if coalesce(p_method, '') not in ('in_person', 'link') then raise exception 'Choose in person or by link'; end if;
  if p_method = 'link' then
    for x in select * from jsonb_array_elements(ppl) loop if coalesce(x->>'email', '') = '' then raise exception '% has no email to send a link to. Add it, or sign in person', x->>'name'; end if; end loop;
    if (select count(distinct q->>'email') from jsonb_array_elements(ppl) q) <> n then raise exception 'Two people have the same email. Each needs their own to sign by link'; end if;
  end if;
  if not public.offer_sign_places_ok((select coalesce(jsonb_agg(case when e->>'kind' = 'date' then e || '{"kind":"name"}' else e end), '[]'::jsonb) from jsonb_array_elements(p_places) e), p_pages, n, false) then raise exception 'Please check the boxes'; end if;
  select * into d from public.offer_drafts where id = p_draft;
  select * into ex from public.offer_signings where draft_id = d.id and round_no = p_round and status not in ('cancelled', 'withdrawn');
  if ex.id is not null then
    if ex.status = 'complete' then raise exception 'Everyone has signed, and the signed copy is being locked'; end if;
    if ex.method = p_method and ex.places = p_places and coalesce(ex.link_changes, false) = p_changes
      -- and it is still called the same, with as many sides: both are on what they were sent
      and exists (select 1 from public.property_offers q where q.id = o.id and q.doc->'name' = o.doc->'name' and jsonb_array_length(q.doc->'sides') = jsonb_array_length(o.doc->'sides')) and (select jsonb_agg(jsonb_build_array(s.name, coalesce(s.email, '')) order by s.position) from public.offer_signers s where s.signing_id = ex.id)
      = (select jsonb_agg(jsonb_build_array(q->>'name', q->>'email') order by t.n) from jsonb_array_elements(ppl) with ordinality t(q, n)) then return jsonb_build_object('ok', true, 'id', ex.id, 'existing', true); end if;
    select string_agg(s.name, ' and ' order by s.position) into who from public.offer_signers s where s.signing_id = ex.id and (s.consent_at is not null or exists (select 1 from public.offer_sign_taps t where t.signer_id = s.id));
    if who is not null and p_again is not true then return jsonb_build_object('ok', false, 'started', who); end if;
    perform public.offer_stop_signings(o.id, null, me, 'Sent again with a change');
  end if;
  perform set_config('offers.fn', 'on', true); perform set_config('offers.doc_any', o.id::text, true);
  insert into public.offer_signings (offer_id, property_id, draft_id, draft_sha256, method, pages, places, places_sha256, cca_pages, released_by, round_no, side, document_id, base_round_id, link_changes)
  values (o.id, o.property_id, d.id, d.sha256, p_method, p_pages, p_places, public.offer_sha(p_places::text), '{}', me, p_round, p_side, p_document, p_base, p_changes) returning id into sid;
  perform set_config('offers.doc_any', '', true);
  for x in select * from jsonb_array_elements(ppl) loop i := i + 1; insert into public.offer_signers (signing_id, position, name, email) values (sid, i, x->>'name', nullif(x->>'email', '')); end loop;
  insert into public.offer_events (property_id, offer_id, actor, kind, detail) values (o.property_id, o.id, me, case when p_round = 1 then 'sign_released' else 'round_presented' end,
    p_event || jsonb_build_object('signing_id', sid, 'draft_id', d.id, 'number', d.number, 'sha256', d.sha256, 'round', p_round, 'side', p_side, 'method', p_method, 'signers', n, 'places', jsonb_array_length(p_places), 'places_sha256', public.offer_sha(p_places::text)));
  perform set_config('offers.fn', '', true);
  return jsonb_build_object('ok', true, 'id', sid, 'existing', false);
end $$;
-- final by itself, as the round that settles it is locked: one side only, once they have signed; two sides, once a round changed nothing and nothing is left to sign. The
-- signed document is that round's own file. A sale is never touched by this: its agreement is still confirmed by Tim, with its date
create function public.doc_any_final() returns trigger language plpgsql security definer set search_path = public as $$
declare o public.property_offers; h text; t text; nm int; was text := coalesce(current_setting('offers.fn', true), '');
begin
  select * into o from public.property_offers where id = new.offer_id;
  if o.doc->>'kind' is distinct from 'any' then return null; end if;
  -- what he changed while it was out and never sent: they have signed it as it went out, so only what is for somebody still to sign stays
  if o.doc ? 'next' then perform set_config('offers.fn', 'on', true); update public.property_offers set doc = public.doc_settled(doc, id) where id = o.id; perform set_config('offers.fn', was, true); end if;
  if not public.doc_signed_as(o.doc, o.id) then return null; end if;
  if jsonb_array_length(o.doc->'sides') = 2 and not (new.doc_round >= 2 and new.changes = 0 and new.outstanding = '[]'::jsonb and not exists (select 1 from public.doc_due(new.document_id, 'purchaser')) and not exists (select 1 from public.doc_due(new.document_id, 'vendor'))) then return null; end if;
  t := to_char(now() at time zone 'Pacific/Auckland', 'FMDD FMMonth YYYY'); select number into nm from public.offer_documents where id = new.document_id;
  insert into public.offer_events (property_id, offer_id, actor, kind, detail) values (o.property_id, o.id, 'system', 'agreement_formed',
    jsonb_build_object('doc', o.doc->>'name', 'document', nm, 'round', new.doc_round, 'number', new.number, 'date', t, 'accepted_at', now(), 'sha256', new.sha256, 'path', new.path)) returning hash into h;
  insert into public.offer_agreements (offer_id, property_id, document_id, round_id, path, sha256, size_bytes, agreement_date, date_text, accepted_at, record, chain_last, confirmed_by, round_sha256, draw_version, terms)
  values (o.id, o.property_id, new.document_id, new.id, new.path, new.sha256, new.size_bytes, (now() at time zone 'Pacific/Auckland')::date, t, now(),
    jsonb_build_object('doc', o.doc->>'name', 'base', jsonb_build_object('round', new.doc_round, 'sha256', new.sha256)), h, 'system', new.sha256, coalesce(new.execution->>'draw_version', 'sign-draw-1'), '{}'::jsonb);
  update public.offer_documents set status = 'agreed', agreed_at = now() where id = new.document_id;
  update public.property_offers set status = 'accepted', status_at = now(), status_by = 'system' where id = o.id;
  return null;
end $$;
create trigger doc_any_final after insert on public.offer_rounds for each row execute function public.doc_any_final();

-- the places remembered for a form: where the boxes were, by who signs first, second and so on. What the form says is never kept: only a print of its words
create table public.doc_forms (
  id uuid primary key default gen_random_uuid(), print text not null unique check (print ~ '^[0-9a-f]{64}$'), name text not null check (length(name) between 1 and 120), pages int not null check (pages between 1 and 400),
  sizes jsonb not null check (jsonb_typeof(sizes) = 'array' and jsonb_array_length(sizes) = pages), boxes jsonb not null check (jsonb_typeof(boxes) = 'array' and length(boxes::text) <= 80000),
  used_at timestamptz not null default now(), away_at timestamptz, created_by text not null, created_at timestamptz not null default now());
comment on table public.doc_forms is 'Doc signer (123): where the boxes go on a form Tim has used before. A print of the form, never its words. away_at: put away, not offered any more.';
alter table public.doc_forms enable row level security;
create policy doc_forms_agent_read on public.doc_forms for select to authenticated using (public.is_agent());
revoke all on public.doc_forms from anon, authenticated;
grant select on public.doc_forms to authenticated;

-- a PDF put in, with its name, its home and who signs. The file is already filed with the home and its print confirmed by the server, as a blank's is. p_key: one tap, one document
create function public.agent_doc_start(p_property uuid, p_key uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare me text := public.offer_agent(); h public.properties; d public.property_documents; f public.doc_forms; nm text; sides jsonb; boxes jsonb; szs jsonb := p->'sizes'; pr text := p->>'print'; np int; bid uuid; oid uuid;
begin
  if p_key is null or jsonb_typeof(p) is distinct from 'object' or length(p::text) > 60000 then raise exception 'Nothing was sent'; end if;
  select * into h from public.properties where id = p_property for update;
  if h.id is null then raise exception 'No such property'; end if;
  select id into oid from public.property_offers where property_id = h.id and doc->>'key' = p_key::text; if oid is not null then return jsonb_build_object('offer_id', oid, 'existing', true); end if;
  if public.property_is_removed(h.id) then raise exception 'That address is a property file in Removed. Put it back first'; end if;
  nm := regexp_replace(public.offer_txt(p, 'name', 120, true, 'a name for the document'), '\s+', ' ', 'g'); sides := public.doc_sides_clean(p->'sides');
  if coalesce(p->>'document_id', '') !~ '^[0-9a-f-]{36}$' then raise exception 'The document hasn''t arrived yet'; end if;
  select * into d from public.property_documents where id = (p->>'document_id')::uuid and property_id = h.id and archived_at is null and mime_type = 'application/pdf' and bucket = 'property-files';
  if d.id is null then raise exception 'The document hasn''t arrived yet'; end if;
  if not exists (select 1 from public.offer_file_hashes x where x.path = d.path and x.sha256 = d.sha256 and x.size_bytes = d.size_bytes) then raise exception 'The document''s fingerprint hasn''t been confirmed by the server yet. Try again'; end if;
  if exists (select 1 from public.offer_blanks b where b.document_id = d.id) then raise exception 'That document has already been started'; end if;
  if jsonb_typeof(szs) is distinct from 'array' or jsonb_array_length(szs) not between 1 and 400 or exists (select 1 from jsonb_array_elements(szs) s where jsonb_typeof(s) <> 'array' or jsonb_array_length(s) <> 2 or not public.offer_num_ok(s->0, 50, 5000) or not public.offer_num_ok(s->1, 50, 5000)) then raise exception 'Please check the page sizes'; end if;
  np := jsonb_array_length(szs); if pr is not null and pr !~ '^[0-9a-f]{64}$' then raise exception 'Nothing was sent'; end if;
  -- one he has placed before: its boxes, for whoever signs in the same order
  select * into f from public.doc_forms where print = pr and pages = np and sizes = szs and away_at is null;
  select coalesce(jsonb_agg((b - 'side' - 'pos') || jsonb_build_object('id', substr(md5(p_key::text || n), 1, 12), 'who', sides->(b->>'side')::int->((b->>'pos')::int - 1)->>'id') order by n), '[]'::jsonb) into boxes
    from jsonb_array_elements(coalesce(f.boxes, '[]'::jsonb)) with ordinality t(b, n) where sides->(b->>'side')::int->((b->>'pos')::int - 1) is not null;
  insert into public.offer_blanks (property_id, document_id, sha256, size_bytes, file_name, pages, sizes, edition, edition_checked, created_by) values (h.id, d.id, d.sha256, d.size_bytes, left(d.name, 200), np, szs, null, false, me) returning id into bid;
  perform set_config('offers.fn', 'on', true);
  insert into public.property_offers (property_id, source, details, buyer_ref, read_at, read_by, entered_by) values (h.id, 'agent', '{"doc":"any"}'::jsonb, nm, now(), me, me) returning id into oid;
  perform set_config('offers.doc_new', oid::text, true);
  update public.property_offers set doc = jsonb_build_object('v', 1, 'kind', 'any', 'key', p_key, 'name', nm, 'blank_id', bid, 'print', pr, 'remember', pr is not null, 'known', f.id is not null, 'sides', sides, 'boxes', public.doc_boxes_clean(boxes, sides, szs), 'by', me, 'at', now()) where id = oid;
  insert into public.offer_events (property_id, offer_id, actor, kind, detail) values (h.id, oid, me, 'doc_started', jsonb_build_object('doc', nm, 'sha256', d.sha256, 'pages', np));
  perform set_config('offers.doc_new', '', true); perform set_config('offers.fn', '', true);
  return jsonb_build_object('offer_id', oid, 'existing', false);
end $$;
-- its name, who signs and the boxes, as he changes them. p_was: what each was when he began, so two pages open can't undo one another (113). While it is out to be signed
-- they are kept beside what went out (next), and nothing anybody signs or reads changes until he sends it again
create function public.agent_doc_places(p_offer uuid, p jsonb, p_was jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare me text := public.offer_agent(); o public.property_offers; b public.offer_blanks; cur jsonb; st jsonb := '{}'; k text; d jsonb; i int; same boolean;
begin
  if jsonb_typeof(p) is distinct from 'object' or p = '{}'::jsonb or jsonb_typeof(p_was) is distinct from 'object' or length(p::text) > 100000 then raise exception 'Nothing to save'; end if;
  select * into o from public.property_offers where id = p_offer for update; if o.id is null or o.doc->>'kind' is distinct from 'any' then raise exception 'No such document'; end if;
  if o.status in ('withdrawn', 'lapsed', 'declined') then raise exception 'This one was stopped'; end if;
  d := public.doc_as_changed(o.doc);
  cur := jsonb_build_object('name', d->'name', 'sides', d->'sides', 'boxes', d->'boxes', 'remember', d->'remember');
  for k in select jsonb_object_keys(p) loop
    if not cur ? k then raise exception 'Nothing to save'; end if;
    if cur->k is distinct from p_was->k and cur->k is distinct from p->k then st := st || jsonb_build_object(k, cur->k); end if;
  end loop;
  if st <> '{}'::jsonb then return jsonb_build_object('ok', false, 'stale', st); end if;
  select * into b from public.offer_blanks where id = (o.doc->>'blank_id')::uuid;
  if p ? 'name' then d := d || jsonb_build_object('name', regexp_replace(public.offer_txt(p, 'name', 120, true, 'a name for the document'), '\s+', ' ', 'g')); end if;
  if p ? 'sides' then d := d || jsonb_build_object('sides', public.doc_sides_clean(p->'sides')); end if;
  if p ? 'remember' then d := d || jsonb_build_object('remember', coalesce(p->>'remember', '') = 'true' and d->>'print' is not null); end if;
  d := d || jsonb_build_object('boxes', public.doc_boxes_clean(coalesce(p->'boxes', d->'boxes'), d->'sides', b.sizes));
  -- a side that has signed is as it was: the name of the document, how many sides, their names and their boxes. An email isn't on it, and is where a later round goes
  if exists (select 1 from public.offer_rounds r where r.offer_id = o.id) then
    same := d->>'name' = o.doc->>'name' and jsonb_array_length(d->'sides') = jsonb_array_length(o.doc->'sides');
    for i in 0..1 loop
      if exists (select 1 from public.offer_rounds r where r.offer_id = o.id and r.side = case i when 0 then 'purchaser' else 'vendor' end) or exists (select 1 from public.offer_agreements a where a.offer_id = o.id) then
        same := same and coalesce((select jsonb_agg(x - 'email' order by n) from jsonb_array_elements(d->'sides'->i) with ordinality t(x, n)), '[]') = coalesce((select jsonb_agg(x - 'email' order by n) from jsonb_array_elements(o.doc->'sides'->i) with ordinality t(x, n)), '[]')
          and public.doc_places(d, case i when 0 then 'purchaser' else 'vendor' end) = public.doc_places(o.doc, case i when 0 then 'purchaser' else 'vendor' end);
      end if;
    end loop;
    if same is not true then raise exception 'They have signed this, so that can''t change now'; end if;
  end if;
  if public.doc_out(o.id) then
    -- put back just as it went out, it is no change at all
    d := (o.doc - 'next') || jsonb_build_object('remember', d->'remember') || case when d->'name' = o.doc->'name' and d->'sides' = o.doc->'sides' and d->'boxes' = o.doc->'boxes' then '{}'::jsonb
      else jsonb_build_object('next', jsonb_build_object('name', d->'name', 'sides', d->'sides', 'boxes', d->'boxes')) end;
  end if;
  perform set_config('offers.fn', 'on', true);
  update public.property_offers set doc = d, buyer_ref = d->>'name' where id = o.id and (doc is distinct from d or buyer_ref is distinct from d->>'name');
  perform set_config('offers.fn', '', true);
  return jsonb_build_object('ok', true, 'doc', d);
end $$;
-- "Leave it as it went out": what he changed since goes, and what is out is all there is
create function public.agent_doc_leave(p_offer uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare o public.property_offers;
begin
  perform public.offer_agent();
  select * into o from public.property_offers where id = p_offer for update; if o.id is null or o.doc->>'kind' is distinct from 'any' then raise exception 'No such document'; end if;
  perform set_config('offers.fn', 'on', true);
  update public.property_offers set doc = doc - 'next' where id = o.id and doc ? 'next';
  perform set_config('offers.fn', '', true);
  return jsonb_build_object('ok', true, 'doc', o.doc - 'next');
end $$;
-- everyone has somewhere to sign
create function public.doc_ready(p_doc jsonb) returns void language plpgsql immutable set search_path = public as $$
declare who text;
begin
  select string_agg(x->>'name', ' and ' order by a, c) into who from jsonb_array_elements(p_doc->'sides') with ordinality s(side, a), jsonb_array_elements(side) with ordinality t(x, c)
    where not exists (select 1 from jsonb_array_elements(p_doc->'boxes') b where b->>'who' = x->>'id' and b->>'kind' = 'signature');
  if who is not null then raise exception 'Place a signature box for %', who; end if;
end $$;
-- it has gone out as he had it: that is the document now, and nothing waits beside it
create function public.doc_keep(p_offer uuid, p_doc jsonb) returns void language plpgsql security definer set search_path = public as $$
begin
  p_doc := p_doc - 'left';
  perform set_config('offers.fn', 'on', true);
  update public.property_offers set doc = p_doc, buyer_ref = p_doc->>'name' where id = p_offer and doc->>'kind' = 'any' and (doc is distinct from p_doc or buyer_ref is distinct from p_doc->>'name');
  perform set_config('offers.fn', '', true);
end $$;
-- sent to the side that signs first. p_seen: the name, who signs and the boxes as he saw them. p_again: he has said yes to replacing one somebody has begun
create function public.agent_doc_release(p_offer uuid, p_method text, p_seen jsonb, p_again boolean default false) returns jsonb language plpgsql security definer set search_path = public as $$
declare me text := public.offer_agent(); o public.property_offers; b public.offer_blanks; x public.property_documents; d public.offer_drafts; mid uuid; r jsonb;
begin
  select * into o from public.property_offers where id = p_offer for update; if o.id is null or o.doc->>'kind' is distinct from 'any' then raise exception 'No such document'; end if;
  if public.offer_hold_active(o.id) or o.status in ('withdrawn', 'lapsed', 'declined') then raise exception 'This one was stopped'; end if;
  if exists (select 1 from public.offer_documents y where y.offer_id = o.id) then raise exception 'They have already signed this'; end if;
  o.doc := public.doc_as_changed(o.doc);   -- what goes out is the document as he has it now. It is kept as such below, once it has gone
  if p_seen is distinct from jsonb_build_object('name', o.doc->'name', 'sides', o.doc->'sides', 'boxes', o.doc->'boxes') then raise exception 'This has changed since you opened it. Look at it again first'; end if;
  perform public.doc_ready(o.doc);
  select * into b from public.offer_blanks where id = (o.doc->>'blank_id')::uuid; select * into d from public.offer_drafts where offer_id = o.id order by number desc limit 1;
  if d.id is null then
    -- what is signed is the document itself, as it was put in: the same file, with the same print
    select * into x from public.property_documents where id = b.document_id;
    if x.path is null or not exists (select 1 from public.offer_file_hashes y where y.path = x.path and y.sha256 = b.sha256 and y.size_bytes = b.size_bytes) then raise exception 'The stored document doesn''t match its fingerprint'; end if;
    perform set_config('offers.doc_any', o.id::text, true);
    insert into public.offer_blank_maps (blank_id, version, places, approved, created_by) values (b.id, 1, '[]'::jsonb, true, me) returning id into mid;
    insert into public.offer_drafts (offer_id, property_id, number, blank_id, blank_sha256, map_id, details, edits, placed, needs, path, sha256, size_bytes, created_by)
      values (o.id, o.property_id, 1, b.id, b.sha256, mid, o.details, '{}'::jsonb, '[]'::jsonb, '[]'::jsonb, x.path, b.sha256, b.size_bytes, me) returning * into d;
    insert into public.offer_draft_approvals (draft_id, sha256, approved_by) values (d.id, d.sha256, me);
    perform set_config('offers.doc_any', '', true);
  end if;
  r := public.doc_signing_put(o, d.id, p_method, b.sizes, public.doc_places(o.doc, 'purchaser'), 1, 'purchaser', null, null, false, p_again, jsonb_build_object('doc', o.doc->>'name'));
  if (r->>'ok')::boolean then perform public.doc_keep(o.id, o.doc); end if;
  -- the places, for the next one of these: by who signs first, second and so on
  if (r->>'ok')::boolean and o.doc->>'print' is not null then
    if (o.doc->>'remember')::boolean then
      insert into public.doc_forms (print, name, pages, sizes, boxes, created_by) values (o.doc->>'print', o.doc->>'name', b.pages, b.sizes,
        (select jsonb_agg((q.b - 'id' - 'who') || jsonb_build_object('side', w.side, 'pos', w.pos) order by q.n) from jsonb_array_elements(o.doc->'boxes') with ordinality q(b, n)
          join lateral (select (s.a - 1)::int side, t.c::int pos from jsonb_array_elements(o.doc->'sides') with ordinality s(one, a), jsonb_array_elements(s.one) with ordinality t(x, c) where t.x->>'id' = q.b->>'who') w on true), me)
      on conflict (print) do update set name = excluded.name, boxes = excluded.boxes, used_at = now(), away_at = null;
    else update public.doc_forms set away_at = now() where print = o.doc->>'print' and away_at is null; end if;
  end if;
  return r;
end $$;
-- the newest round goes to the other side, once he has looked at it. p_places: only the initials beside each change; a side's own boxes are put in here
create function public.agent_doc_present(p_offer uuid, p_method text, p_places jsonb, p_checked boolean, p_changes boolean default null, p_again boolean default false) returns jsonb language plpgsql security definer set search_path = public as $$
declare me text := public.offer_agent(); o public.property_offers; doc_ public.offer_documents; last public.offer_rounds; base public.offer_signings; side_ text; n int; i int; m record; x jsonb; mk public.offer_sign_marks; own jsonb; r jsonb;
  lc boolean := coalesce(p_changes, (select link_changes_default from public.offer_settings limit 1), false);
begin
  select * into o from public.property_offers where id = p_offer for update; if o.id is null or o.doc->>'kind' is distinct from 'any' then raise exception 'No such document'; end if;
  if public.offer_hold_active(o.id) or o.status in ('withdrawn', 'lapsed', 'declined') then raise exception 'This one was stopped'; end if;
  if exists (select 1 from public.offer_agreements a where a.offer_id = o.id) then raise exception 'Everyone has signed this'; end if;
  select * into doc_ from public.offer_documents where offer_id = o.id and status = 'open'; if doc_.id is null then raise exception 'The first side signs it before it goes on'; end if;
  last := public.offer_doc_last(doc_.id);
  if p_checked is not true then raise exception 'Look at Round % first', last.doc_round; end if;
  o.doc := public.doc_as_changed(o.doc);
  if not public.doc_signed_as(o.doc, o.id) then raise exception 'The people who signed aren''t the ones named on this document, so it can''t go on. Start it again'; end if;
  side_ := case when last.side = 'purchaser' then 'vendor' else 'purchaser' end; n := jsonb_array_length(o.doc->'sides'->case side_ when 'vendor' then 1 else 0 end); perform public.doc_ready(o.doc);
  select * into base from public.offer_signings where id = last.signing_id;
  own := public.doc_places(o.doc, side_);
  if exists (select 1 from public.offer_rounds r where r.document_id = doc_.id and r.side = side_) then
    select coalesce(jsonb_agg(e order by t.k), '[]'::jsonb) into own from jsonb_array_elements(own) with ordinality t(e, k) where e->>'why' = 'block' and (e->>'signer')::int in (select public.doc_due(doc_.id, side_)); end if;
  if jsonb_typeof(p_places) is distinct from 'array' or exists (select 1 from jsonb_array_elements(p_places) e where e->>'why' is distinct from 'change' or e->>'kind' is distinct from 'initial') or not public.offer_sign_places_ok(p_places, base.pages, n, false) then raise exception 'Please check the signing places'; end if;
  -- everyone initials each change the other side made, beside it, as on an agreement (021)
  for m in select k.id from public.offer_sign_marks_live k where k.signing_id = last.signing_id and not public.offer_own_kind(k.kind) loop
    for i in 1..n loop if not exists (select 1 from jsonb_array_elements(p_places) e where e->>'id' = 'chg:' || m.id || ':s' || i) then raise exception 'Please check the signing places: everyone initials each change made in Round %', last.doc_round; end if; end loop;
  end loop;
  for x in select * from jsonb_array_elements(p_places) loop
    select * into mk from public.offer_sign_marks_live k where k.id::text = x->>'ref' and k.signing_id in (select r.signing_id from public.offer_rounds r where r.document_id = doc_.id);
    if mk.id is null or x->>'id' <> 'chg:' || mk.id || ':s' || (x->>'signer') or (x->>'page')::int <> mk.page or public.offer_gap(x, public.offer_change_rect(mk.kind, mk.geometry)) > 60 then raise exception 'Please check the signing places: initials for a change go beside it'; end if;
  end loop;
  r := public.doc_signing_put(o, doc_.draft_id, p_method, base.pages, own || p_places, last.doc_round + 1, side_, doc_.id, last.id, lc, p_again,
    jsonb_build_object('doc', o.doc->>'name', 'document', doc_.number, 'checked_round', last.doc_round, 'checked_sha256', last.sha256, 'link_changes', lc));
  if (r->>'ok')::boolean then perform public.doc_keep(o.id, o.doc); end if;
  return r;
end $$;

-- ── 6. The shared rules, with one more branch each ─────────────────────────────
-- Each change is a few words put into one line, for doc.kind 'any' only: with no mark, or a sale's, every one of these does exactly what it did. They are read here with
-- their comments and spaces left out, for live keeps some of them without the comments the migrations have. [function, the words there now, the words put in their place]
do $x$ declare
  E text[][] := array[
    -- a document that isn't the agreement has no chattels to initial
    ['guard_offer_signing_chattels()', $a$if not whole then return new; end if;$a$, $b$if not whole or public.doc_any(new.offer_id) then return new; end if;$b$],
    -- nor the two guides, nor the reminder about chattels; and initials are drawn only when there is somewhere to put them
    ['offer_sign_do_tap(uuid,text)', $a$if g.round_no = 1 and (not exists$a$, $b$if g.round_no = 1 and not public.doc_any(g.offer_id) and (not exists$b$],
    ['offer_sign_do_tap(uuid,text)', $a$if g.side = 'vendor' and not exists$a$, $b$if g.side = 'vendor' and not public.doc_any(g.offer_id) and not exists$b$],
    ['offer_sign_do_tap(uuid,text)', $a$if ink->>'sig_png' is null or ink->>'init_png' is null then$a$, $b$if ink->>'sig_png' is null or (ink->>'init_png' is null and public.doc_place_initials(g.id, p_place)) then$b$],
    ['offer_sign_do_marks(uuid,text,text)', $a$if coalesce(p_init, '') !~ '^data:image/png;base64,[A-Za-z0-9+/=]+$' or length(p_init) > 200000 or length(p_init) < 150 then$a$,
      $b$if (coalesce(p_init, '') <> '' or public.doc_init_needed(g.id, s.id)) and (coalesce(p_init, '') !~ '^data:image/png;base64,[A-Za-z0-9+/=]+$' or length(p_init) > 200000 or length(p_init) < 150) then$b$],
    -- initials drawn later, for a change they are making: added beside the same signature, which stays as it was first used
    ['offer_sign_do_marks(uuid,text,text)', $a$if exists (select 1 from public.offer_sign_taps_live t where t.signer_id = s.id) then$a$,
      $b$if public.doc_any(g.offer_id) and public.offer_sign_ink(s.id)->>'init_png' is null and public.offer_sign_ink(s.id)->>'sig_png' = p_sig and coalesce(p_init, '') <> '' then insert into public.offer_sign_redraws (signing_id, signer_id, sig_png, init_png, by_name) values (g.id, s.id, p_sig, p_init, left(s.name, 254)); return; end if; if exists (select 1 from public.offer_sign_taps_live t where t.signer_id = s.id) then$b$],
    ['offer_sign_do_marks(uuid,text,text)', $a$set sig_png = p_sig, init_png = p_init, marks_at = now()$a$, $b$set sig_png = p_sig, init_png = nullif(p_init, ''), marks_at = now()$b$],
    -- it has no further terms to number
    ['offer_sign_do_change(uuid,uuid,text,integer,jsonb,uuid,jsonb)', $a$if p_kind = 'insert' and (p_geometry->>'text') ~ $a$, $b$if p_kind = 'insert' and not public.doc_any(g.offer_id) and (p_geometry->>'text') ~ $b$],
    ['offer_sign_do_change(uuid,uuid,text,integer,jsonb,uuid,jsonb)', $a$return jsonb_build_object('id', p_id, 'reopened', reopened,$a$, $b$return public.doc_any_json(g.offer_id) || jsonb_build_object('id', p_id, 'reopened', reopened,$b$],
    -- a phone or an email is often what a form is for
    ['offer_private_hit(uuid,text)', $a$if o.id is null or t = '' then return null; end if;$a$, $b$if o.id is null or t = '' or public.doc_any(o.id) then return null; end if;$b$],
    -- a date box is filled in, never tapped. A sale's places can't be of that kind (offer_sign_places_ok)
    ['offer_sign_required(uuid,integer)', $a$where g.id = p_signing and (e->>'signer')::int = p_position$a$, $b$where g.id = p_signing and (e->>'signer')::int = p_position and e->>'kind' <> 'date'$b$],
    -- what the signer's page and the locked copy are given: the document's own name, and the dates
    ['offer_sign_open(text,text,text)', $a$return jsonb_build_object('ok', true, 'first',$a$, $b$return public.doc_any_json(g.offer_id) || jsonb_build_object('ok', true, 'first',$b$],
    ['offer_sign_state(text,text)', $a$'signing', jsonb_build_object('status', g.status,$a$, $b$'signing', public.doc_any_json(g.offer_id) || jsonb_build_object('status', g.status,$b$],
    ['offer_round_material(uuid)', $a$return jsonb_build_object('signing_id', g.id, 'offer_id', o.id,$a$, $b$return public.doc_any_json(o.id) || jsonb_build_object('signing_id', g.id, 'offer_id', o.id,$b$],
    ['offer_round_material(uuid)', $a$'places', g.places || coalesce($a$, $b$'places', public.doc_dated(g.id, g.places) || coalesce($b$],
    ['offer_round_material(uuid)', $a$'taps', (select coalesce(jsonb_agg(jsonb_build_object('place_id', t.place_id, 'signer', s.position, 'at', t.at)$a$, $b$'taps', public.doc_date_taps(g.id, true) || (select coalesce(jsonb_agg(jsonb_build_object('place_id', t.place_id, 'signer', s.position, 'at', t.at)$b$],
    ['offer_doc_layers(uuid,integer)', $a$'places', g.places || coalesce($a$, $b$'places', public.doc_dated(g.id, g.places) || coalesce($b$],
    ['offer_doc_layers(uuid,integer)', $a$'taps', (select coalesce(jsonb_agg(jsonb_build_object('place_id', t.place_id, 'signer', s.position)$a$, $b$'taps', public.doc_date_taps(g.id, false) || (select coalesce(jsonb_agg(jsonb_build_object('place_id', t.place_id, 'signer', s.position)$b$],
    -- the signed copy goes to each person who signed it, at the address he has for them now, and to nobody else
    ['offer_mail_allowed(uuid,text,uuid)', $a$if p_kind in ('sign_link', 'reopened') then$a$,
      $b$if public.doc_any(o.id) and p_kind not in ('sign_link', 'reopened') then return coalesce((select array_agg(q.e) from (select coalesce(nullif(lower(trim(o.doc->'sides'->case g.side when 'vendor' then 1 else 0 end->(s.position - 1)->>'email')), ''), lower(trim(s.email)), '') e from public.offer_signers s join public.offer_signings g on g.id = s.signing_id where s.id = p_signer and g.offer_id = p_offer and s.finished_at is not null and s.void_at is null and p_kind = case g.side when 'vendor' then 'agreed_vendors' else 'agreed_purchasers' end) q where q.e <> ''), '{}'); end if; if p_kind in ('sign_link', 'reopened') then$b$],
    -- somebody who signs one is not a buyer of the home it is about, nor its owner
    ['person_link_after()', $a$if new.person_id is not null then select contact_id into pc$a$, $b$if public.doc_any(g.offer_id) then return null; end if; if new.person_id is not null then select contact_id into pc$b$],
    -- and it is no part of a sale: not on the timeline, and its own name wherever an offer would be called one
    ['timeline_json(property_timelines)', $a$from public.offer_agreements g where g.property_id = t.property_id and$a$, $b$from public.offer_agreements g where not public.doc_any(g.offer_id) and g.property_id = t.property_id and$b$],
    ['timeline_seller_view(property_timelines)', $a$from public.offer_agreements g where g.property_id = t.property_id and$a$, $b$from public.offer_agreements g where not public.doc_any(g.offer_id) and g.property_id = t.property_id and$b$],
    ['timeline_fell_clean(property_timelines)', $a$from public.offer_agreements g where g.property_id = t.property_id and$a$, $b$from public.offer_agreements g where not public.doc_any(g.offer_id) and g.property_id = t.property_id and$b$],
    ['search_rows()', $a$from public.property_offers o join public.properties p on p.id = o.property_id;$a$,
      $b$from public.property_offers o join public.properties p on p.id = o.property_id where not public.doc_any(o.id); return query select o.property_id, null::uuid, o.id, 'offer', 'document', null::jsonb, o.received_at, 'doc-signer/{pid}/' || o.id, false, array[o.doc->>'name', (select string_agg(x->>'name', ' and ') from jsonb_array_elements(o.doc->'sides') s, jsonb_array_elements(s) x), p.address], null::uuid, null::timestamptz from public.property_offers o join public.properties p on p.id = o.property_id where public.doc_any(o.id);$b$],
    ['diary_tags_json(uuid)', $a$'Offer, ' || to_char(f.received_at at time zone 'Pacific/Auckland', 'FMDD Mon YYYY')$a$, $b$coalesce(case when public.doc_any(f.id) then f.doc->>'name' end, 'Offer, ' || to_char(f.received_at at time zone 'Pacific/Auckland', 'FMDD Mon YYYY'))$b$],
    ['property_remove_block(uuid)', $a$if exists (select 1 from public.property_offers x where x.property_id = p_id) or exists$a$,
      $b$if exists (select 1 from public.property_offers x where x.property_id = p_id and public.doc_any(x.id)) then return 'A document for signing was made for this file, so this file can''t be removed'; end if; if exists (select 1 from public.property_offers x where x.property_id = p_id) or exists$b$]];
  i int; f regprocedure; d text;
begin
  for i in 1..array_length(E, 1) loop
    f := ('public.' || E[i][1])::regprocedure; d := pg_get_functiondef(f);
    if length(d) - length(replace(d, E[i][2], '')) <> length(E[i][2]) then raise exception '123: % isn''t as expected', E[i][1]; end if;
    execute replace(d, E[i][2], E[i][3]);
  end loop;
end $x$;

-- ── 7. Who may call what ───────────────────────────────────────────────────────
revoke all on function public.doc_listed(uuid), public.doc_facts_now(uuid, uuid), public.doc_print(uuid, uuid), public.doc_row(uuid, uuid), public.doc_owner_kept(uuid), public.guard_doc_facts(),
  public.agent_doc_home(uuid, text, boolean), public.agent_doc_read(uuid, uuid), public.agent_doc_save(uuid, uuid, jsonb, jsonb), public.agent_doc_offer(uuid, jsonb, uuid), public.agent_doc_drop(uuid) from public, anon, authenticated;
grant execute on function public.agent_doc_home(uuid, text, boolean), public.agent_doc_read(uuid, uuid), public.agent_doc_save(uuid, uuid, jsonb, jsonb), public.agent_doc_offer(uuid, jsonb, uuid), public.agent_doc_drop(uuid) to authenticated;
revoke all on function public.offer_sign_doc(text), public.doc_any(uuid), public.doc_any_json(uuid), public.doc_init_needed(uuid, uuid), public.doc_place_initials(uuid, text), public.doc_dated(uuid, jsonb), public.doc_date_taps(uuid, boolean), public.doc_places(jsonb, text), public.doc_due(uuid, text), public.doc_sides_clean(jsonb), public.doc_boxes_clean(jsonb, jsonb, jsonb), public.doc_signing_put(public.property_offers, uuid, text, jsonb, jsonb, int, text, uuid, uuid, boolean, boolean, jsonb), public.doc_any_final(), public.doc_ready(jsonb),
  public.doc_out(uuid), public.doc_as_changed(jsonb), public.doc_settled(jsonb, uuid), public.doc_signed_as(jsonb, uuid), public.doc_keep(uuid, jsonb), public.agent_doc_leave(uuid),
  public.agent_doc_start(uuid, uuid, jsonb), public.agent_doc_places(uuid, jsonb, jsonb), public.agent_doc_release(uuid, text, jsonb, boolean), public.agent_doc_present(uuid, text, jsonb, boolean, boolean, boolean) from public, anon, authenticated;
grant execute on function public.agent_doc_start(uuid, uuid, jsonb), public.agent_doc_places(uuid, jsonb, jsonb), public.agent_doc_leave(uuid), public.agent_doc_release(uuid, text, jsonb, boolean), public.agent_doc_present(uuid, text, jsonb, boolean, boolean, boolean) to authenticated;
grant execute on function public.offer_sign_doc(text) to service_role;
