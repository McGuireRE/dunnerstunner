-- 138: one short process for every appraisal and listing (Tim, 2 January 2027: "it would be better working on optimising the existing process"; "build it", 10:27am).
-- A home and its owners start an appraisal, and nothing else. The draft agreement is made when he goes on to it, with no fee on it until he taps "Proceed to quote".
-- NOT applied. Tests: tests/one-process-rollback.js, tests/one-process-local.js (with the two-at-once test). Undo: 138_one_process_undo.sql.
--
-- No new table or column, and no stored row is changed by this file. No signed-record trigger is touched, and nothing sealed or signed is read differently.
-- New: agent_home_start and agent_home_agree (Tim's only), and agreements_offers_then_fee, a trigger that stops an agreement begun this way going out with no fee. Replaced, checked first: agreement_after, for the one moment a package comes across by itself, and ask_for and appraisal_asks_kept, for one kind of appraisal that doesn't exist until this is live
-- (setup.basic with setup.extras, a list): its questions are asked only once he adds them, and it is sent saying so. agent_quick_list (122) stays as it is: the page that called it may still be open somewhere.
set local lock_timeout = '5s';
do $x$ begin
  if md5((select prosrc from pg_proc where oid = 'public.ask_for(public.appraisal_views)'::regprocedure)) <> '73eade93d1f8dee30812e37d5d94b466' then
    raise exception 'ask_for has changed since 138 was written. Bring its new lines in first'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_asks_kept()'::regprocedure)) <> 'b87623818b15a6e087e5b11a2ef0dce0' then
    raise exception 'appraisal_asks_kept has changed since 138 was written. Bring its new lines in first'; end if;
  -- the home is filed and its appraisal started through this one, so its rules (an address already on file, one that looks the same) stay in one place
  if md5((select prosrc from pg_proc where oid = 'public.agent_appraisal_create(uuid,text,text,boolean,uuid)'::regprocedure)) <> 'c69dfc94eb6b44ed9b4a11dd43d80715' then
    raise exception 'agent_appraisal_create has changed since 138 was written. Read it again first'; end if;
  -- a short appraisal still says how the home was inspected and what the price rests on, through this one
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_basic_ready()'::regprocedure)) <> '79b84e075f31197051be3444bf7ecc95' then
    raise exception 'appraisal_basic_ready has changed since 138 was written. Read it again first'; end if;
end $x$;

create or replace function public.ask_for(v public.appraisal_views) returns jsonb language sql stable security definer set search_path = public as $f$
  select case when v.setup->'basic' is not distinct from 'true'::jsonb and jsonb_typeof(v.setup->'extras') is not distinct from 'array' and not (v.setup->'extras' ? 'ask')
      then (case when v.asks is not null then public.ask_set(v.asks) else public.ask_defaults() end) || '{"mode":"none"}'::jsonb
    when v.asks is not null then public.ask_set(v.asks)
    when v.setup->'basic' is not distinct from 'true'::jsonb and jsonb_typeof(v.setup->'extras') is distinct from 'array' then public.ask_defaults() || '{"mode":"none"}'::jsonb
    else public.ask_defaults() end
$f$;
-- as it is sent: questions he wrote and then took off go as "nothing asked", because the sent copy's own set is what is read after that
do $x$ declare d text; a text := 'new.status = ''sent'' and new.asks is null then'; begin
  d := pg_get_functiondef('public.appraisal_asks_kept()'::regprocedure);
  if length(d) - length(replace(d, a, '')) <> length(a) then raise exception '138: appraisal_asks_kept isn''t as expected'; end if;
  execute replace(d, a, 'new.status = ''sent'' and (new.asks is null or (new.setup->''basic'' = ''true''::jsonb and jsonb_typeof(new.setup->''extras'') = ''array'' and not (new.setup->''extras'' ? ''ask''))) then');
end $x$;

-- "Which home?": the home, its owners and a short appraisal, all of them or none. p_key: the same key again gives the same answer. p_property: a home on file (or on a lead); without
-- it, p_address is filed. p_people: [{ legal_name, pref_name, email, phone }], or empty for a home whose owners are on file. p_template: whose words it starts with (his usual one when
-- null). p_another: start a new one even though there is one he could carry on with, or one they already have.
create function public.agent_home_start(p_key uuid, p_property uuid, p_address text, p_different boolean, p_people jsonb, p_template uuid default null, p_another boolean default false) returns jsonb language plpgsql security definer set search_path = public as $$
declare addr text := btrim(regexp_replace(coalesce(p_address, ''), '\s+', ' ', 'g')); pid uuid := p_property; x jsonb; r public.property_people; who jsonb := '[]'::jsonb; nm text; em text; j jsonb; aid uuid; v public.appraisal_views;
  snap public.appraisal_snapshots; taken uuid[] := '{}'; pos int; today text := to_char(now() at time zone 'Pacific/Auckland', 'YYYY-MM-DD');
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_key is null then raise exception 'That couldn''t be read. Open the page again'; end if;
  perform pg_advisory_xact_lock(hashtext('home start ' || p_key::text));
  select * into v from public.appraisal_views a where a.setup->>'startKey' = p_key::text order by a.created_at limit 1;
  if v.id is not null then return jsonb_build_object('property_id', v.property_id, 'appraisal_id', v.id, 'there', false); end if;

  -- the people, checked before anything is made
  if jsonb_typeof(coalesce(p_people, '[]'::jsonb)) <> 'array' then raise exception 'Add the owner''s full legal name'; end if;
  if jsonb_array_length(coalesce(p_people, '[]'::jsonb)) > 10 then raise exception 'At most 10 owners at once'; end if;
  for x in select value from jsonb_array_elements(coalesce(p_people, '[]'::jsonb)) loop
    if jsonb_typeof(x) <> 'object' then raise exception 'That couldn''t be read. Open the page again'; end if;
    nm := btrim(regexp_replace(coalesce(x->>'legal_name', ''), '\s+', ' ', 'g')); em := lower(btrim(coalesce(x->>'email', '')));
    if nm = '' and em = '' then continue; end if;
    if nm = '' then raise exception 'Add the full legal name for %', em; end if;
    if length(nm) > 200 or length(em) > 200 then raise exception 'That name or email is too long'; end if;
    if em <> '' and em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Check the email for %', nm; end if;
    if exists (select 1 from jsonb_array_elements(who) w where public.norm_name(w->>'legal_name') = public.norm_name(nm)) then raise exception '% is there twice', nm; end if;
    if em <> '' and exists (select 1 from jsonb_array_elements(who) w where w->>'email' = em) then raise exception 'Two owners share an email. Leave one of them empty'; end if;
    who := who || jsonb_build_object('legal_name', nm, 'pref_name', left(btrim(coalesce(x->>'pref_name', '')), 100), 'email', em, 'phone', left(btrim(coalesce(x->>'phone', '')), 60));
  end loop;
  if jsonb_array_length(who) = 0 and (pid is null or not exists (select 1 from public.property_people o where o.property_id = pid and o.role = 'owner' and btrim(o.legal_name) <> '')) then
    raise exception 'Add the owner''s full legal name'; end if;

  if pid is null then perform pg_advisory_xact_lock(hashtext('quick list home ' || lower(addr)));   -- the same new address from two places at once (the lock 122 takes for it)
  else
    perform 1 from public.properties where id = pid for update; if not found then raise exception 'That home isn''t on file any more. Choose it again'; end if;
    if not coalesce(p_another, false) then
      -- the one he was part way through, or the one they already have: whichever is newer. Never one from before the home changed hands, or one put away
      select a.* into v from public.appraisal_views a where a.property_id = pid and a.status not in ('sent', 'archived') and public.timeline_in_cycle(pid, a.created_at)
        and not exists (select 1 from public.record_shelf h where h.kind = 'appraisal' and h.record_id = a.id) order by a.created_at desc limit 1;
      select s.* into snap from public.appraisal_snapshots s where s.property_id = pid and public.timeline_in_cycle(pid, s.sent_at) and not public.appraisal_withdrawn(s.id)
        and exists (select 1 from public.appraisal_views a where a.id = s.appraisal_id and public.timeline_in_cycle(pid, a.created_at))
        and not exists (select 1 from public.record_shelf h where h.kind = 'appraisal' and h.record_id = s.appraisal_id) order by s.sent_at desc limit 1;
      if snap.id is not null and coalesce(snap.content->>'valid_until', '') < today then snap := null; end if;
      aid := case when v.id is not null and (snap.id is null or v.created_at > snap.sent_at) then v.id else snap.appraisal_id end; end if;
  end if;
  if aid is null then
    j := public.agent_appraisal_create(pid, addr, 'standard', coalesce(p_different, false), coalesce(p_template, (select t.id from public.appraisal_templates t where t.is_default and t.archived_at is null order by t.created_at limit 1)));
    aid := (j->>'appraisal_id')::uuid; pid := (j->>'property_id')::uuid;
    -- short: page one only, with none of the extras his template would otherwise switch on. What they say stays in the set-up, for when he adds them
    update public.appraisal_views a set setup = a.setup || jsonb_build_object('basic', true, 'market', true, 'extras', '[]'::jsonb, 'header', 'own', 'reviews', '{"on": false}'::jsonb, 'home', '{"on": false}'::jsonb, 'startKey', p_key) where a.id = aid;
    j := jsonb_build_object('property_id', pid, 'appraisal_id', aid, 'there', false);
  else j := jsonb_build_object('property_id', pid, 'appraisal_id', aid, 'there', true); end if;

  -- onto the home's file: nobody twice, nobody left off, and nobody merged with someone else. An empty email is filled; a different one is said
  if jsonb_array_length(who) > 0 then
    perform 1 from public.property_people where property_id = pid order by id for update;
    for x in select value from jsonb_array_elements(who) loop
      r := null; em := x->>'email'; nm := x->>'legal_name';
      if em <> '' then select * into r from public.property_people o where o.property_id = pid and o.role <> 'former' and lower(btrim(o.email)) = em order by o.position, o.created_at limit 1; end if;
      if r.id is not null and btrim(r.legal_name) <> '' and not public.same_person_name(r.legal_name, nm) then
        raise exception '% is on this home''s file with that email. Check the owners', btrim(r.legal_name) using detail = 'property ' || pid::text; end if;
      if r.id is null then select * into r from public.property_people o where o.property_id = pid and o.role <> 'former' and public.norm_name(o.legal_name) = public.norm_name(nm) order by (o.role = 'owner') desc, o.position, o.created_at limit 1;
        if r.id is not null and em <> '' and btrim(r.email) <> '' then raise exception 'This home''s file has a different email for %', btrim(r.legal_name) using detail = 'property ' || pid::text; end if; end if;
      -- the same person written a little differently, when nobody else here is that person and the emails can't say otherwise
      if r.id is null then select * into r from public.property_people o where o.property_id = pid and o.role <> 'former' and not (o.id = any(taken)) and (em = '' or btrim(o.email) = '') and public.same_person_name(o.legal_name, nm)
        and not exists (select 1 from jsonb_array_elements(who) w where w->>'legal_name' <> nm and (public.norm_name(w->>'legal_name') = public.norm_name(o.legal_name) or (w->>'email' <> '' and w->>'email' = lower(btrim(o.email))))) order by (o.role = 'owner') desc, o.position, o.created_at limit 1; end if;
      if r.id = any(taken) then raise exception 'Two of these owners are the same person on this home''s file. Check the owners' using detail = 'property ' || pid::text; end if;
      if r.id is null then
        select coalesce(max(o.position), 0) + 1 into pos from public.property_people o where o.property_id = pid and o.role <> 'former';
        insert into public.property_people (property_id, position, legal_name, pref_name, email, phone, source, name_from, role) values (pid, pos, nm, x->>'pref_name', em, x->>'phone', 'agent', 'agent', 'owner') returning * into r;
      elsif r.role <> 'owner' or public.norm_name(r.legal_name) <> public.norm_name(nm) or (btrim(r.email) = '' and em <> '') or (btrim(r.pref_name) = '' and x->>'pref_name' <> '') or (btrim(r.phone) = '' and x->>'phone' <> '') then
        update public.property_people o set role = 'owner', legal_name = case when public.norm_name(o.legal_name) = public.norm_name(nm) then o.legal_name else nm end, name_from = case when public.norm_name(o.legal_name) = public.norm_name(nm) then o.name_from else 'agent' end, email = case when btrim(o.email) = '' then em else o.email end,
          pref_name = case when btrim(o.pref_name) = '' then x->>'pref_name' else o.pref_name end, phone = case when btrim(o.phone) = '' then x->>'phone' else o.phone end where o.id = r.id; end if;
      taken := taken || r.id;
    end loop;
    select * into r from public.property_people o where o.property_id = pid and o.role = 'owner' and btrim(o.legal_name) <> '' and not (o.id = any(taken)) order by o.position, o.created_at limit 1;
    if found then raise exception '% is on this home''s file as an owner. Put them back here, or take them off on the home''s own page first', btrim(r.legal_name) using detail = 'property ' || pid::text; end if;
  end if;
  return j;
end $$;

-- "On to the agreement": this appraisal's home gets its draft agreement, with the owners on its file, or the draft already begun. His fee is never put on here: an owner can read
-- their own agreement's record, and he shows it when he is ready. Tapping it twice, or on two devices, makes one agreement
create function public.agent_home_agree(p_appraisal uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare me text := lower(coalesce(auth.jwt()->>'email', 'agent')); v public.appraisal_views; pid uuid; pr public.properties; ag public.agreements; gid uuid; x record; m public.agreement_people; taken uuid[] := '{}'; pos int; ans jsonb; made boolean := false; j jsonb; q jsonb; n int := 0;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into v from public.appraisal_views where id = p_appraisal; if not found then raise exception 'That appraisal isn''t on file any more'; end if;
  pid := v.property_id; if pid is null then raise exception 'Choose the home this appraisal is for first'; end if;
  if not public.timeline_in_cycle(pid, v.created_at) then raise exception 'This appraisal is from before the home changed hands. Start a new one'; end if;
  if exists (select 1 from public.record_shelf h where h.kind = 'appraisal' and h.record_id = v.id) then raise exception 'This appraisal has been put away. Bring it back first'; end if;
  -- the draft agreement first, then its people, then the home: the order autosave and signing take them in, so neither waits for the other for ever (as 122)
  select a.id into gid from public.agreements a where a.property_id = pid and a.status = 'draft' and public.timeline_in_cycle(pid, a.created_at) order by a.created_at desc limit 1;
  if gid is not null then perform 1 from public.agreements where id = gid for update; perform 1 from public.agreement_people where agreement_id = gid order by id for update; end if;
  select * into pr from public.properties where id = pid for update; if not found then raise exception 'That home isn''t on file any more'; end if;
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
  if not exists (select 1 from public.property_people o where o.property_id = pid and o.role = 'owner' and btrim(o.legal_name) <> '')
    and not exists (select 1 from public.agreement_people p where p.agreement_id = ag.id and btrim(p.legal_name) <> '') then raise exception 'Add the owner''s full legal name on the home''s page first' using detail = 'property ' || pid::text; end if;

  if ag.id is null then
    -- what the home's file already says, as an agreement started from its page takes it. Not what was disclosed about it: they are asked again
    ans := coalesce(public.pick(pr.ownership, array['capacity', 'entity']), '{}'::jsonb) || coalesce(pr.description, '{}'::jsonb) || coalesce(public.pick(pr.disclosures, array['hazards', 'hazOther']), '{}'::jsonb);
    q := jsonb_build_object('v', 2, 'appraisal', v.id);
    insert into public.agreements (property_id, address, status, config, answers) values (pid, pr.address, 'draft',
      jsonb_build_object('appr', 'pending', 'mktMode', 'later', 'pkg', 'Later|0', 'aml', 'Manual', 'approach', 'invited', 'title', coalesce(pr.title_ref, ''), 'owners', coalesce(pr.owners_on_title, ''), 'quick', q), ans) returning * into ag;
    made := true;
  elsif ag.config->'quick'->>'appraisal' is distinct from v.id::text then
    -- what he has said about the marketing (quick.mk) stays said. A draft begun another way has its own answer about it already, so it is never taken as still to be asked
    q := case when jsonb_typeof(ag.config->'quick') = 'object' then (ag.config->'quick') - 'later' else '{"mk": true}'::jsonb end;
    update public.agreements set config = coalesce(config, '{}'::jsonb) || jsonb_build_object('quick', q || jsonb_build_object('v', coalesce(q->'v', '2'::jsonb), 'appraisal', v.id)) where id = ag.id; n := 1;
  end if;

  -- the home's owners who aren't on it yet. One who is there, by name or by email, is left exactly as the agreement has them. Nobody is ever left off without a word: an owner with no
  -- name yet, and two who share an email or a name, are said, and nothing is made
  select coalesce(nullif(lower(btrim(o.email)), ''), nullif(btrim(o.pref_name), ''), btrim(o.phone)) said into x from public.property_people o where o.property_id = pid and o.role = 'owner' and btrim(o.legal_name) = ''
    and btrim(coalesce(o.email, '') || coalesce(o.pref_name, '') || coalesce(o.phone, '')) <> ''
    and not exists (select 1 from public.agreement_people p where p.agreement_id = ag.id and btrim(p.legal_name) <> '' and btrim(o.email) <> '' and lower(btrim(p.email)) = lower(btrim(o.email))
      and not exists (select 1 from public.property_people q where q.property_id = pid and q.role = 'owner' and btrim(q.legal_name) <> '' and lower(btrim(q.email)) = lower(btrim(o.email)))) order by o.position, o.created_at limit 1;
  if found then raise exception 'Add the full legal name for % on the home''s page first', x.said using detail = 'property ' || pid::text; end if;
  select coalesce(max(p.position), 0) into pos from public.agreement_people p where p.agreement_id = ag.id;
  for x in select o.legal_name, o.pref_name, lower(btrim(o.email)) email, o.phone from public.property_people o where o.property_id = pid and o.role = 'owner' and btrim(o.legal_name) <> '' order by o.position, o.created_at loop
    m := null; select * into m from public.agreement_people p where p.agreement_id = ag.id and public.norm_name(p.legal_name) = public.norm_name(x.legal_name) order by (p.id = any(taken)), p.position limit 1;
    if m.id is null and x.email <> '' then select * into m from public.agreement_people p where p.agreement_id = ag.id and lower(btrim(p.email)) = x.email order by p.position limit 1;
      if m.id is not null and btrim(m.legal_name) <> '' and (m.id = any(taken) or not public.same_person_name(m.legal_name, x.legal_name)) then
        raise exception '% and % share an email. Leave one of them empty', btrim(m.legal_name), btrim(x.legal_name) using detail = 'property ' || pid::text; end if; end if;
    if m.id = any(taken) then raise exception '% is on this home''s file twice. Check the owners', btrim(x.legal_name) using detail = 'property ' || pid::text; end if;
    if m.id is null then pos := pos + 1; n := 1;
      insert into public.agreement_people (agreement_id, position, legal_name, pref_name, email, phone) values (ag.id, pos, btrim(x.legal_name), x.pref_name, x.email, x.phone) returning * into m; end if;
    -- on the agreement by email alone, with no name yet: nobody without one is asked to sign, so it goes on now. With what the
    -- file calls them and their phone, which would otherwise be written over by the draft's older ones
    if btrim(m.legal_name) = '' then n := 1; update public.agreement_people set legal_name = btrim(x.legal_name), pref_name = coalesce(nullif(btrim(x.pref_name), ''), pref_name), phone = coalesce(nullif(btrim(x.phone), ''), phone) where id = m.id; end if;
    taken := taken || m.id;
  end loop;

  j := jsonb_build_object('property_id', pid, 'agreement_id', ag.id, 'appraisal_id', v.id);
  if made or n > 0 then insert into public.agreement_events (agreement_id, actor, kind, detail) values (ag.id, me, case when made then 'created' else 'quick_list' end, jsonb_build_object('via', 'quick listing', 'answer', j)); end if;
  return j;
end $$;

-- the package in Your campaign goes onto an agreement begun this way by itself, as he first opens it, which can be days after it was begun. Like the appraisal's link (135), that is not
-- him saying anything about the home, so it never copies the agreement's older title, owners and answers over what the file has had put right since. Only these lines are added
do $x$ declare d text := pg_get_functiondef('public.agreement_after()'::regprocedure); a text := $a$  if new.property_id is null then return new; end if;
$a$; b text := $b$  if new.property_id is null then return new; end if;
  if tg_op = 'UPDATE' and new.config->'quick'->>'mk' = 'camp' and old.config->'quick'->>'mk' is null and row(coalesce(new.config->>'title', ''), coalesce(new.config->>'owners', '')) is not distinct from row(coalesce(old.config->>'title', ''), coalesce(old.config->>'owners', ''))
     and row(new.property_id, new.status, new.address, new.answers) is not distinct from row(old.property_id, old.status, old.address, old.answers) then return new; end if;   -- the package in Your campaign coming across by itself (138), as above
$b$; begin
  if md5((select prosrc from pg_proc where oid = 'public.agreement_after()'::regprocedure)) <> '9fc919656afb9193d2b1cd5b4430e9e0' then raise exception 'agreement_after has changed since 138 was written. Bring its new lines in first'; end if;
  execute replace(d, a, b);
  if md5((select prosrc from pg_proc where oid = 'public.agreement_after()'::regprocedure)) <> 'd1221c6bf5f2775ffb6b39dff08f192b' then raise exception '138: agreement_after did not come out as written'; end if;
end $x$;

-- and the other side of that: an agreement begun this way never goes to a lawyer, to the owners or to be signed before its fee is on it, whatever the page does. Only ever a draft's first
-- step out, and only one begun this way (config.quick.v is 2, which nothing had before this). After 119's own look at a choice of fees, which says more (triggers go by name)
create function public.agreement_fee_first() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if old.status = 'draft' and new.status in ('sent', 'parked', 'signed') and new.config->'quick'->>'v' is not distinct from '2' and public.fee_missing(new.config) is not null then
    raise exception 'The fee isn''t on the agreement yet. Tap "Proceed to quote" first'; end if;
  return new;
end $$;
create trigger agreements_offers_then_fee before update of status on public.agreements for each row execute function public.agreement_fee_first();

revoke all on function public.agreement_fee_first() from public, anon, authenticated;
revoke all on function public.agent_home_start(uuid, uuid, text, boolean, jsonb, uuid, boolean), public.agent_home_agree(uuid) from public, anon, authenticated;
grant execute on function public.agent_home_start(uuid, uuid, text, boolean, jsonb, uuid, boolean), public.agent_home_agree(uuid) to authenticated;
