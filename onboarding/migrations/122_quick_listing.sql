-- 122: the quick listing (Tim, 30 December 2026: "if someone says, hey, I want you to list my house, I need to get things going straight away").
-- One tap on "List a home" makes the property, a draft agency agreement with its people and a draft basic appraisal, all of them or none.
-- The build note is onboarding/QUICK-LISTING-PLAN.md, part A. NOT applied. Tests: tests/quick-listing-rollback.js and tests/quick-listing-race.js.
-- Undo: 122_quick_listing_undo.sql. (121 belongs to the Leads chart; this file needs nothing from it.)
--
-- No new table, and no stored row is changed by this file. No trigger that protects a signed record is touched.
-- New: agent_quick_list (Tim's only), and appraisal_basic_ready with its trigger on appraisal_views (a basic appraisal says how the home was inspected, and
--   shows a recent sale or why there are none, or it isn't sent; and an updated version starts without it, because saying it again is his own statement).
-- Replaced, checked first: appraisal_snapshot_build (one condition: a basic appraisal gets no closing panel, which belongs to page two. Nothing else is
--   different, and copies already sent never change); and four an owner's own page calls, each only ever stricter (Tim's own are as they were): once somebody has signed the
--   agreement, vendor_set_legal takes the answer about legal advice only if it is the one they signed under, vendor_send_to_lawyer (both of them) sends nothing, and
--   vendor_upsert_person adds nobody and changes nobody's legal name or email. Those are on what was signed. Nothing anybody signed is touched.
set local lock_timeout = '5s';
do $x$ begin
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '32f447e76cb50fd0c7611b51993b128b' then
    raise exception 'appraisal_snapshot_build has changed since 122 was written. Bring its new lines in first'; end if;
  -- agent_quick_list files the home and starts the appraisal through this one, so its rules (an address already on file, one that looks the same) stay in one place
  if md5((select prosrc from pg_proc where oid = 'public.agent_appraisal_create(uuid,text,text,boolean,uuid)'::regprocedure)) <> 'c69dfc94eb6b44ed9b4a11dd43d80715' then
    raise exception 'agent_appraisal_create has changed since 122 was written. Read it again first'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.vendor_set_legal(uuid,text)'::regprocedure)) <> 'a537585004acc7c0f2433ed2c444f39f'
    or md5((select prosrc from pg_proc where oid = 'public.vendor_send_to_lawyer(uuid,text,text,text)'::regprocedure)) <> '46c91061383047ff376af37117b9f500'
    or md5((select prosrc from pg_proc where oid = 'public.vendor_send_to_lawyer(uuid,text,text,text,text)'::regprocedure)) <> '95e46cbe825c67c65b60cfb5b58491c6'
    or md5((select prosrc from pg_proc where oid = 'public.vendor_upsert_person(uuid,uuid,text,text,text,text)'::regprocedure)) <> '29cf1a0b43f7ae3709499ca3ffa1d1b1' then
    raise exception 'vendor_set_legal, vendor_send_to_lawyer or vendor_upsert_person has changed since 122 was written. Bring its new lines in first'; end if;
end $x$;

-- the sealed copy of a basic appraisal: no closing panel
do $x$ declare d text; a text := 'if coalesce(r.setup->>''v'', '''') <> '''' and not exists (select 1 from jsonb_array_elements(secs) s where s->>''type'' = ''closer'') then'; begin
  d := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception '122: appraisal_snapshot_build isn''t as expected'; end if;
  execute replace(d, a, 'if coalesce(r.setup->>''v'', '''') <> '''' and r.setup->''basic'' is distinct from ''true''::jsonb and not exists (select 1 from jsonb_array_elements(secs) s where s->>''type'' = ''closer'') then');
end $x$;

-- once somebody has signed the agreement, the next owner can't change what it says: [function, the words it goes after, the words put in]
do $x$ declare
  E text[][] := array[
    ['vendor_set_legal(uuid,text)', E'then raise exception ''Invalid choice''; end if;\n', E'  if exists (select 1 from public.agreement_people where agreement_id = a and signed_at is not null) and exists (select 1 from public.agreements where id = a and legal->>''choice'' in (''have'', ''waive'')) then\n    if not exists (select 1 from public.agreements where id = a and legal->>''choice'' = choice) then raise exception ''Someone has already signed this agreement, so the answer about legal advice can''''t change now''; end if;\n    update public.agreements set status = ''sent'' where id = a and status = ''parked''; return;\n  end if;\n'],
    ['vendor_send_to_lawyer(uuid,text,text,text)', E'  perform public.require_open(a);\n', E'  if exists (select 1 from public.agreement_people where agreement_id = a and signed_at is not null) then raise exception ''Someone has already signed this agreement, so it can''''t go to a lawyer from here. Please ring Tim''; end if;\n'],
    ['vendor_send_to_lawyer(uuid,text,text,text,text)', E'  perform public.require_open(a);\n', E'  if exists (select 1 from public.agreement_people where agreement_id = a and signed_at is not null) then raise exception ''Someone has already signed this agreement, so it can''''t go to a lawyer from here. Please ring Tim''; end if;\n'],
    ['vendor_upsert_person(uuid,uuid,text,text,text,text)', E'  perform public.require_open(a);\n', E'  if exists (select 1 from public.agreement_people where agreement_id = a and signed_at is not null) and (pid is null or exists (select 1 from public.agreement_people where id = pid and agreement_id = a\n    and ((legal_name <> '''' and legal_name is distinct from p_legal) or (email <> '''' and user_id is distinct from auth.uid() and lower(email) is distinct from lower(p_email))))) then\n    raise exception ''Someone has already signed this agreement, so who is on it can''''t change now. Please ring Tim''; end if;\n']];
  i int; f regprocedure; d text;
begin
  for i in 1..array_length(E, 1) loop
    f := ('public.' || E[i][1])::regprocedure; d := pg_get_functiondef(f);
    if length(d) - length(replace(d, E[i][2], '')) <> length(E[i][2]) then raise exception '122: % isn''t as expected', E[i][1]; end if;
    execute replace(d, E[i][2], E[i][2] || E[i][3]);
  end loop;
end $x$;

-- a basic appraisal going out says how the home was inspected, and what the price rests on: the REA's rule 10.2 and 10.3. The words are checked in what is
-- about to be sealed, not only in the set-up. An ordinary appraisal is never looked at here
create function public.appraisal_basic_ready() returns trigger language plpgsql security definer set search_path = public as $$
declare saw text := new.setup->>'inspected'; none text := btrim(regexp_replace(coalesce(new.setup->>'noSales', ''), '\s+', ' ', 'g')); said jsonb := case when jsonb_typeof(new.sections) = 'array' then new.sections else '[]'::jsonb end;
begin
  -- an updated version is a copy of the last one: how he inspected the home this time isn't copied with it, nor the words that say so
  if tg_op = 'INSERT' and new.status is distinct from 'sent' and new.setup->'basic' = 'true'::jsonb and saw is not null then
    new.setup := new.setup - 'inspected';
    if jsonb_typeof(new.sections) = 'array' then
      new.sections := (select coalesce(jsonb_agg(s order by n), '[]'::jsonb) from jsonb_array_elements(said) with ordinality t(s, n) where not (s->>'type' = 'para' and s->>'text' in ('Inspected in person.', 'Inspected by video link.'))); end if;
    return new; end if;
  if new.status is distinct from 'sent' or new.setup->'basic' is distinct from 'true'::jsonb then return new; end if;
  if tg_op = 'UPDATE' and old.status = 'sent' then return new; end if;
  if saw is null or saw not in ('person', 'video') then raise exception 'Say how you inspected the home first'; end if;
  if not exists (select 1 from jsonb_array_elements(said) s where s->>'type' = 'para' and s->>'text' = case saw when 'person' then 'Inspected in person.' else 'Inspected by video link.' end) then
    raise exception 'The appraisal doesn''t say how you inspected the home. Open it again, then give it to them'; end if;
  if exists (select 1 from public.appraisal_comps c where c.appraisal_id = new.id and c.shown and c.status = 'sold') then return new; end if;
  if none = '' then raise exception 'Tick a recent sale, or say why there are no comparable sales'; end if;
  if not exists (select 1 from jsonb_array_elements(said) s where s->>'type' = 'para' and btrim(regexp_replace(coalesce(s->>'text', ''), '\s+', ' ', 'g')) = none) then
    raise exception 'The appraisal doesn''t say why there are no comparable sales. Open it again, then give it to them'; end if;
  return new;
end $$;
create trigger appraisal_views_basic before insert or update of status on public.appraisal_views for each row execute function public.appraisal_basic_ready();

-- "List a home": everything or nothing. p_key: the same key again gives the same answer. p_property: a home on file (or on a lead); without it, p_address is filed,
-- under agent_appraisal_create's own rules. p_people: [{ legal_name, pref_name, email, phone }].
-- What only the sellers can say (the four questions, ownership, the guide, what happened before signing, legal advice) is never put in here
create function public.agent_quick_list(p_key uuid, p_property uuid, p_address text, p_different boolean, p_people jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare me text := lower(coalesce(auth.jwt()->>'email', 'agent')); addr text := btrim(regexp_replace(coalesce(p_address, ''), '\s+', ' ', 'g')); pid uuid := p_property; pr public.properties; ag public.agreements; x jsonb; r public.agreement_people; o public.agreement_people;
  who jsonb := '[]'::jsonb; nm text; em text; j jsonb; aid uuid; snap public.appraisal_snapshots; sent jsonb; gid uuid; fee jsonb := '{}'::jsonb; ans jsonb; made boolean := false; pos int; today date := (now() at time zone 'Pacific/Auckland')::date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_key is null then raise exception 'That couldn''t be read. Open List a home again'; end if;
  perform pg_advisory_xact_lock(hashtext('quick list ' || p_key::text));
  select e.detail->'answer' into j from public.agreement_events e where e.kind in ('created', 'quick_list') and e.detail->>'key' = p_key::text order by e.id limit 1;
  if j is not null then return j; end if;

  -- the people, checked before anything is made
  if jsonb_typeof(p_people) is distinct from 'array' then raise exception 'Add the owner''s full legal name'; end if;
  if jsonb_array_length(p_people) > 10 then raise exception 'At most 10 owners at once'; end if;
  for x in select value from jsonb_array_elements(p_people) loop
    if jsonb_typeof(x) <> 'object' then raise exception 'That couldn''t be read. Open List a home again'; end if;
    nm := btrim(regexp_replace(coalesce(x->>'legal_name', ''), '\s+', ' ', 'g')); em := lower(btrim(coalesce(x->>'email', '')));
    if nm = '' and em = '' then continue; end if;
    if nm = '' then raise exception 'Add the full legal name for %', em; end if;
    if length(nm) > 200 or length(em) > 200 then raise exception 'That name or email is too long'; end if;
    if em <> '' and em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Check the email for %', nm; end if;
    if exists (select 1 from jsonb_array_elements(who) w where public.norm_name(w->>'legal_name') = public.norm_name(nm)) then raise exception '% is there twice', nm; end if;
    if em <> '' and exists (select 1 from jsonb_array_elements(who) w where w->>'email' = em) then raise exception 'Two owners share an email. Leave one of them empty'; end if;
    who := who || jsonb_build_object('legal_name', nm, 'pref_name', left(btrim(coalesce(x->>'pref_name', '')), 100), 'email', em, 'phone', left(btrim(coalesce(x->>'phone', '')), 60));
  end loop;
  if jsonb_array_length(who) = 0 then raise exception 'Add the owner''s full legal name'; end if;

  if pid is null then perform pg_advisory_xact_lock(hashtext('quick list home ' || lower(addr)));   -- the same new address from two places at once
  else
    -- the draft agreement first, then its people, then the home: the order autosave and signing take them in, so neither waits for the other for ever
    select a.id into gid from public.agreements a where a.property_id = pid and a.status = 'draft' and public.timeline_in_cycle(pid, a.created_at) order by a.created_at desc limit 1;
    if gid is not null then perform 1 from public.agreements where id = gid for update; perform 1 from public.agreement_people where agreement_id = gid order by id for update; end if;
    select * into pr from public.properties where id = pid for update; if not found then raise exception 'That home isn''t on file any more. Choose it again'; end if;
    -- an agreement already out, or signed by anyone, is never added to from here
    select * into ag from public.agreements a where a.property_id = pid and a.status not in ('ended', 'cancelled') and public.timeline_in_cycle(pid, a.created_at)
        and (a.status <> 'draft' or a.signed_at is not null or exists (select 1 from public.agreement_people p where p.agreement_id = a.id and p.signed_at is not null)) order by a.created_at desc limit 1;
    if ag.id is not null then
      raise exception '%', case ag.status when 'sent' then 'An agreement for this home is already with them to sign' when 'parked' then 'An agreement for this home is with their lawyer'
        when 'signed' then 'The agreement for this home is signed, and waiting for you to countersign' when 'countersigned' then 'This home is already listed. Its agreement is signed'
        else 'Someone has already signed the agreement for this home' end using detail = 'agreement ' || ag.id::text; end if;
    -- looked at again now both are held: still this home's draft, and still the newest. One started while this waited can't be waited for with the home held
    select * into ag from public.agreements a where a.property_id = pid and a.status = 'draft' and public.timeline_in_cycle(pid, a.created_at) order by a.created_at desc limit 1;
    if ag.id is not null and ag.id is distinct from gid then
      begin select * into ag from public.agreements where id = ag.id for update nowait; exception when lock_not_available then ag.status := null; end;
      if ag.status is distinct from 'draft' or ag.property_id is distinct from pid or exists (select 1 from public.agreement_people p where p.agreement_id = ag.id and p.signed_at is not null) then
        raise exception 'This home''s agreement is being changed just now. Try again'; end if; end if;
    -- an appraisal they already have, still valid, not withdrawn and not put away: no new one is made
    select s.* into snap from public.appraisal_snapshots s where s.property_id = pid and public.timeline_in_cycle(pid, s.sent_at) and not public.appraisal_withdrawn(s.id)
        and not exists (select 1 from public.record_shelf h where h.kind = 'appraisal' and h.record_id = s.appraisal_id) order by s.sent_at desc limit 1;
    if snap.id is not null and (snap.content->>'valid_until') is not null and snap.content->>'valid_until' >= to_char(today, 'YYYY-MM-DD') then
      aid := snap.appraisal_id; sent := jsonb_build_object('snapshot_id', snap.id, 'chain_id', snap.chain_id, 'version', snap.version, 'sent_at', snap.sent_at); end if;
    -- otherwise the one this agreement was started with, or a basic one already begun here
    if aid is null then
      select v.id into aid from public.appraisal_views v where v.property_id = pid and v.status <> 'sent' and public.timeline_in_cycle(pid, v.created_at) and (v.id::text = ag.config->'quick'->>'appraisal' or v.setup->'basic' = 'true'::jsonb)
        and not exists (select 1 from public.record_shelf h where h.kind = 'appraisal' and h.record_id = v.id) order by (v.id::text = ag.config->'quick'->>'appraisal') desc nulls last, v.updated_at desc limit 1; end if;
  end if;

  if aid is null then
    j := public.agent_appraisal_create(pid, addr, 'standard', coalesce(p_different, false), (select t.id from public.appraisal_templates t where t.is_default and t.archived_at is null order by t.created_at limit 1));
    aid := (j->>'appraisal_id')::uuid; pid := (j->>'property_id')::uuid;
    update public.appraisal_views set setup = setup || '{"basic": true, "market": true}'::jsonb where id = aid;
    select * into pr from public.properties where id = pid;
  end if;

  if ag.id is null then
    -- his usual fee, when he has put one in his settings: the percentage, and the least it comes to
    select jsonb_strip_nulls(jsonb_build_object('aboveType', 'whole', 'pct', nullif(btrim(coalesce(s.usual->>'pct', '')), ''), 'min', nullif(btrim(coalesce(s.usual->>'min', '')), ''))) into fee from public.signup_settings s limit 1;
    if fee is null or not (fee ? 'pct') then fee := '{}'::jsonb; end if;
    -- what the home's file already says, as an agreement started from its page takes it. Not what was disclosed about it: they are asked again
    ans := coalesce(public.pick(pr.ownership, array['capacity', 'entity']), '{}'::jsonb) || coalesce(pr.description, '{}'::jsonb) || coalesce(public.pick(pr.disclosures, array['hazards', 'hazOther']), '{}'::jsonb);
    insert into public.agreements (property_id, address, status, config, answers) values (pid, pr.address, 'draft',
      jsonb_build_object('appr', 'pending', 'mktMode', 'later', 'pkg', 'Later|0', 'aml', 'Manual', 'approach', 'invited', 'title', coalesce(pr.title_ref, ''), 'owners', coalesce(pr.owners_on_title, ''), 'quick', jsonb_build_object('v', 1, 'appraisal', aid)) || fee, ans) returning * into ag;
    made := true;
  elsif ag.config->'quick'->>'appraisal' is distinct from aid::text then
    update public.agreements set config = coalesce(config, '{}'::jsonb) || jsonb_build_object('quick', jsonb_build_object('v', 1, 'appraisal', aid)) where id = ag.id;
  end if;

  -- nobody twice, nobody left off, and nothing typed there changed: an empty email is filled, a different one is said, and so is another name with the same email
  select coalesce(max(p.position), 0) into pos from public.agreement_people p where p.agreement_id = ag.id;
  for x in select value from jsonb_array_elements(who) loop
    r := null; em := x->>'email';
    select * into r from public.agreement_people p where p.agreement_id = ag.id and public.norm_name(p.legal_name) = public.norm_name(x->>'legal_name') order by p.position limit 1;
    if em <> '' then   -- somebody else there with that email, whether this one is new to the agreement or has none on it yet
      select * into o from public.agreement_people p where p.agreement_id = ag.id and p.id is distinct from r.id and lower(btrim(p.email)) = em order by p.position limit 1;
      if o.id is not null then
        raise exception '% is already on this agreement with that email. Check the owners', coalesce(nullif(btrim(o.legal_name), ''), 'Someone with no name yet') using detail = 'agreement ' || ag.id::text; end if; end if;
    if r.id is null then pos := pos + 1;
      insert into public.agreement_people (agreement_id, position, legal_name, pref_name, email, phone) values (ag.id, pos, x->>'legal_name', x->>'pref_name', em, x->>'phone');
    elsif em <> '' and btrim(coalesce(r.email, '')) = '' then update public.agreement_people set email = em where id = r.id;
    elsif em <> '' and lower(btrim(r.email)) <> em then
      raise exception 'The agreement already started for this home has a different email for %', r.legal_name using detail = 'agreement ' || ag.id::text; end if;
  end loop;

  j := jsonb_build_object('property_id', pid, 'agreement_id', ag.id, 'appraisal_id', aid, 'appraisal_sent', sent);
  insert into public.agreement_events (agreement_id, actor, kind, detail) values (ag.id, me, case when made then 'created' else 'quick_list' end, jsonb_build_object('via', 'quick listing', 'key', p_key, 'answer', j));
  return j;
end $$;

revoke all on function public.agent_quick_list(uuid, uuid, text, boolean, jsonb), public.appraisal_basic_ready() from public, anon, authenticated;
grant execute on function public.agent_quick_list(uuid, uuid, text, boolean, jsonb) to authenticated;
do $x$ begin
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '58c55aa80dcd34c74e1542ff3143f363' then raise exception '122: appraisal_snapshot_build did not come out as written'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.vendor_set_legal(uuid,text)'::regprocedure)) <> '2f0f6eeaaf94bc57f3b05c1188ab39eb' or md5((select prosrc from pg_proc where oid = 'public.vendor_send_to_lawyer(uuid,text,text,text)'::regprocedure)) <> 'a35ff34d113c3577b35e5d1b8873b2a1'
    or md5((select prosrc from pg_proc where oid = 'public.vendor_send_to_lawyer(uuid,text,text,text,text)'::regprocedure)) <> 'd06cc3fee6d5ef920de5839b3b1be2a8' or md5((select prosrc from pg_proc where oid = 'public.vendor_upsert_person(uuid,uuid,text,text,text,text)'::regprocedure)) <> '1d3162d9fb7d791fa41b7535a7151c64' then
    raise exception '122: one of the owners'' own functions did not come out as written'; end if;
end $x$;
