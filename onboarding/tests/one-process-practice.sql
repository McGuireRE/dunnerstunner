-- Made by tests/one-process-rollback.js from 138 and tests/one-process-rollback.sql: rebuild it after any change to either. Raises at its end, so nothing is kept.
-- Rollback test for migration 138 (one short process). tests/one-process-rollback.js puts the whole migration inside the block, so one statement applies it, runs the checks and
-- then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented homes, people and figures only; no email.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; j2 jsonb; pid uuid; aid uuid; ag uuid; a2 uuid; p2 uuid; tp uuid; k uuid := gen_random_uuid(); n0 int; n1 int; v public.appraisal_views; cfg jsonb; ans jsonb; d0 jsonb;
  agent text; owner1 text; b_agr text; b_people text; b_pp text; b_sig text; b_snaps text; b_views text; b_funcs text; b_trg text; b_pol text; b_tab text; b_asks text; td text := to_char(now() at time zone 'Pacific/Auckland', 'YYYY-MM-DD');
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e7', 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_agr from public.agreements q; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_sig from public.signatures q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_people from public.agreement_people q; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_pp from public.property_people q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_snaps from public.appraisal_snapshots q; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_views from public.appraisal_views q;
  select md5(coalesce(string_agg(public.ask_for(q)::text, '|' order by q.id), '')) into b_asks from public.appraisal_views q;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('ask_for', 'appraisal_asks_kept', 'agreement_after');
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into b_trg from pg_trigger where not tgisinternal; select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) into b_pol from pg_policies q where schemaname = 'public';
  select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) into b_tab from information_schema.columns c where c.table_schema = 'public';

set local lock_timeout = '5s';
do $x$ begin
  if md5((select prosrc from pg_proc where oid = 'public.ask_for(public.appraisal_views)'::regprocedure)) <> '73eade93d1f8dee30812e37d5d94b466' then
    raise exception 'ask_for has changed since 138 was written. Bring its new lines in first'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_asks_kept()'::regprocedure)) <> 'b87623818b15a6e087e5b11a2ef0dce0' then
    raise exception 'appraisal_asks_kept has changed since 138 was written. Bring its new lines in first'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.agent_appraisal_create(uuid,text,text,boolean,uuid)'::regprocedure)) <> 'c69dfc94eb6b44ed9b4a11dd43d80715' then
    raise exception 'agent_appraisal_create has changed since 138 was written. Read it again first'; end if;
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
do $x$ declare d text; a text := 'new.status = ''sent'' and new.asks is null then'; begin
  d := pg_get_functiondef('public.appraisal_asks_kept()'::regprocedure);
  if length(d) - length(replace(d, a, '')) <> length(a) then raise exception '138: appraisal_asks_kept isn''t as expected'; end if;
  execute replace(d, a, 'new.status = ''sent'' and (new.asks is null or (new.setup->''basic'' = ''true''::jsonb and jsonb_typeof(new.setup->''extras'') = ''array'' and not (new.setup->''extras'' ? ''ask''))) then');
end $x$;

create function public.agent_home_start(p_key uuid, p_property uuid, p_address text, p_different boolean, p_people jsonb, p_template uuid default null, p_another boolean default false) returns jsonb language plpgsql security definer set search_path = public as $$
declare addr text := btrim(regexp_replace(coalesce(p_address, ''), '\s+', ' ', 'g')); pid uuid := p_property; x jsonb; r public.property_people; who jsonb := '[]'::jsonb; nm text; em text; j jsonb; aid uuid; v public.appraisal_views;
  snap public.appraisal_snapshots; taken uuid[] := '{}'; pos int; today text := to_char(now() at time zone 'Pacific/Auckland', 'YYYY-MM-DD');
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_key is null then raise exception 'That couldn''t be read. Open the page again'; end if;
  perform pg_advisory_xact_lock(hashtext('home start ' || p_key::text));
  select * into v from public.appraisal_views a where a.setup->>'startKey' = p_key::text order by a.created_at limit 1;
  if v.id is not null then return jsonb_build_object('property_id', v.property_id, 'appraisal_id', v.id, 'there', false); end if;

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
    update public.appraisal_views a set setup = a.setup || jsonb_build_object('basic', true, 'market', true, 'extras', '[]'::jsonb, 'header', 'own', 'reviews', '{"on": false}'::jsonb, 'home', '{"on": false}'::jsonb, 'startKey', p_key) where a.id = aid;
    j := jsonb_build_object('property_id', pid, 'appraisal_id', aid, 'there', false);
  else j := jsonb_build_object('property_id', pid, 'appraisal_id', aid, 'there', true); end if;

  if jsonb_array_length(who) > 0 then
    perform 1 from public.property_people where property_id = pid order by id for update;
    for x in select value from jsonb_array_elements(who) loop
      r := null; em := x->>'email'; nm := x->>'legal_name';
      if em <> '' then select * into r from public.property_people o where o.property_id = pid and o.role <> 'former' and lower(btrim(o.email)) = em order by o.position, o.created_at limit 1; end if;
      if r.id is not null and btrim(r.legal_name) <> '' and not public.same_person_name(r.legal_name, nm) then
        raise exception '% is on this home''s file with that email. Check the owners', btrim(r.legal_name) using detail = 'property ' || pid::text; end if;
      if r.id is null then select * into r from public.property_people o where o.property_id = pid and o.role <> 'former' and public.norm_name(o.legal_name) = public.norm_name(nm) order by (o.role = 'owner') desc, o.position, o.created_at limit 1;
        if r.id is not null and em <> '' and btrim(r.email) <> '' then raise exception 'This home''s file has a different email for %', btrim(r.legal_name) using detail = 'property ' || pid::text; end if; end if;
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

create function public.agent_home_agree(p_appraisal uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare me text := lower(coalesce(auth.jwt()->>'email', 'agent')); v public.appraisal_views; pid uuid; pr public.properties; ag public.agreements; gid uuid; x record; m public.agreement_people; taken uuid[] := '{}'; pos int; ans jsonb; made boolean := false; j jsonb; q jsonb; n int := 0;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into v from public.appraisal_views where id = p_appraisal; if not found then raise exception 'That appraisal isn''t on file any more'; end if;
  pid := v.property_id; if pid is null then raise exception 'Choose the home this appraisal is for first'; end if;
  if not public.timeline_in_cycle(pid, v.created_at) then raise exception 'This appraisal is from before the home changed hands. Start a new one'; end if;
  if exists (select 1 from public.record_shelf h where h.kind = 'appraisal' and h.record_id = v.id) then raise exception 'This appraisal has been put away. Bring it back first'; end if;
  select a.id into gid from public.agreements a where a.property_id = pid and a.status = 'draft' and public.timeline_in_cycle(pid, a.created_at) order by a.created_at desc limit 1;
  if gid is not null then perform 1 from public.agreements where id = gid for update; perform 1 from public.agreement_people where agreement_id = gid order by id for update; end if;
  select * into pr from public.properties where id = pid for update; if not found then raise exception 'That home isn''t on file any more'; end if;
  select * into ag from public.agreements a where a.property_id = pid and a.status not in ('ended', 'cancelled') and public.timeline_in_cycle(pid, a.created_at)
      and (a.status <> 'draft' or a.signed_at is not null or exists (select 1 from public.agreement_people p where p.agreement_id = a.id and p.signed_at is not null)) order by a.created_at desc limit 1;
  if ag.id is not null then
    raise exception '%', case ag.status when 'sent' then 'An agreement for this home is already with them to sign' when 'parked' then 'An agreement for this home is with their lawyer'
      when 'signed' then 'The agreement for this home is signed, and waiting for you to countersign' when 'countersigned' then 'This home is already listed. Its agreement is signed'
      else 'Someone has already signed the agreement for this home' end using detail = 'agreement ' || ag.id::text; end if;
  select * into ag from public.agreements a where a.property_id = pid and a.status = 'draft' and public.timeline_in_cycle(pid, a.created_at) order by a.created_at desc limit 1;
  if ag.id is not null and ag.id is distinct from gid then
    begin select * into ag from public.agreements where id = ag.id for update nowait; exception when lock_not_available then ag.status := null; end;
    if ag.status is distinct from 'draft' or ag.property_id is distinct from pid or exists (select 1 from public.agreement_people p where p.agreement_id = ag.id and p.signed_at is not null) then
      raise exception 'This home''s agreement is being changed just now. Try again'; end if; end if;
  if not exists (select 1 from public.property_people o where o.property_id = pid and o.role = 'owner' and btrim(o.legal_name) <> '')
    and not exists (select 1 from public.agreement_people p where p.agreement_id = ag.id and btrim(p.legal_name) <> '') then raise exception 'Add the owner''s full legal name on the home''s page first' using detail = 'property ' || pid::text; end if;

  if ag.id is null then
    ans := coalesce(public.pick(pr.ownership, array['capacity', 'entity']), '{}'::jsonb) || coalesce(pr.description, '{}'::jsonb) || coalesce(public.pick(pr.disclosures, array['hazards', 'hazOther']), '{}'::jsonb);
    q := jsonb_build_object('v', 2, 'appraisal', v.id);
    insert into public.agreements (property_id, address, status, config, answers) values (pid, pr.address, 'draft',
      jsonb_build_object('appr', 'pending', 'mktMode', 'later', 'pkg', 'Later|0', 'aml', 'Manual', 'approach', 'invited', 'title', coalesce(pr.title_ref, ''), 'owners', coalesce(pr.owners_on_title, ''), 'quick', q), ans) returning * into ag;
    made := true;
  elsif ag.config->'quick'->>'appraisal' is distinct from v.id::text then
    q := case when jsonb_typeof(ag.config->'quick') = 'object' then (ag.config->'quick') - 'later' else '{"mk": true}'::jsonb end;
    update public.agreements set config = coalesce(config, '{}'::jsonb) || jsonb_build_object('quick', q || jsonb_build_object('v', coalesce(q->'v', '2'::jsonb), 'appraisal', v.id)) where id = ag.id; n := 1;
  end if;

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
    if btrim(m.legal_name) = '' then n := 1; update public.agreement_people set legal_name = btrim(x.legal_name), pref_name = coalesce(nullif(btrim(x.pref_name), ''), pref_name), phone = coalesce(nullif(btrim(x.phone), ''), phone) where id = m.id; end if;
    taken := taken || m.id;
  end loop;

  j := jsonb_build_object('property_id', pid, 'agreement_id', ag.id, 'appraisal_id', v.id);
  if made or n > 0 then insert into public.agreement_events (agreement_id, actor, kind, detail) values (ag.id, me, case when made then 'created' else 'quick_list' end, jsonb_build_object('via', 'quick listing', 'answer', j)); end if;
  return j;
end $$;

do $x$ declare d text := pg_get_functiondef('public.agreement_after()'::regprocedure); a text := $a$  if new.property_id is null then return new; end if;
$a$; b text := $b$  if new.property_id is null then return new; end if;
  if tg_op = 'UPDATE' and new.config->'quick'->>'mk' = 'camp' and old.config->'quick'->>'mk' is null and row(coalesce(new.config->>'title', ''), coalesce(new.config->>'owners', '')) is not distinct from row(coalesce(old.config->>'title', ''), coalesce(old.config->>'owners', ''))
     and row(new.property_id, new.status, new.address, new.answers) is not distinct from row(old.property_id, old.status, old.address, old.answers) then return new; end if;   -- the package in Your campaign coming across by itself (138), as above
$b$; begin
  if md5((select prosrc from pg_proc where oid = 'public.agreement_after()'::regprocedure)) <> '9fc919656afb9193d2b1cd5b4430e9e0' then raise exception 'agreement_after has changed since 138 was written. Bring its new lines in first'; end if;
  execute replace(d, a, b);
  if md5((select prosrc from pg_proc where oid = 'public.agreement_after()'::regprocedure)) <> 'd1221c6bf5f2775ffb6b39dff08f192b' then raise exception '138: agreement_after did not come out as written'; end if;
end $x$;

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

  -- ── what it leaves alone ──
  if coalesce(( b_agr = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.agreements q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no agreement changed'); end if;
  if coalesce(( b_people = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.agreement_people q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no person on an agreement changed'); end if;
  if coalesce(( b_pp = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.property_people q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no person on a home changed'); end if;
  if coalesce(( b_sig = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no signature changed'); end if;
  if coalesce(( b_snaps = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_snapshots q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no sent copy changed'); end if;
  if coalesce(( b_views = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_views q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no appraisal changed'); end if;
  if coalesce(( b_asks = (select md5(coalesce(string_agg(public.ask_for(q)::text, '|' order by q.id), '')) from public.appraisal_views q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('every appraisal asks what it asked'); end if;
  if coalesce(( b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('ask_for', 'appraisal_asks_kept', 'agreement_after', 'agent_home_start', 'agent_home_agree', 'agreement_fee_first'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no other function changed'); end if;
  if coalesce(( b_trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal and tgname <> 'agreements_offers_then_fee')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no trigger changed'); end if;
  if coalesce(( b_pol = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) from pg_policies q where schemaname = 'public')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no policy changed'); end if;
  if coalesce(( b_tab = (select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) from information_schema.columns c where c.table_schema = 'public')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no table and no column added'); end if;
  if coalesce(( (select bool_and(not has_function_privilege('anon', p.oid, 'execute') and has_function_privilege('authenticated', p.oid, 'execute') and p.prosecdef and p.proconfig = array['search_path=public']) and count(*) = 2 from pg_proc p where p.proname in ('agent_home_start', 'agent_home_agree'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody signed out can call them'); end if;
  if coalesce(( (select bool_and(not has_function_privilege('anon', p.oid, 'execute') and not has_function_privilege('authenticated', p.oid, 'execute') and p.prosecdef) and count(*) = 2 from pg_proc p where p.proname in ('ask_for', 'appraisal_asks_kept'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and the two it changed are still nobody''s to call'); end if;

  -- ── who, and what is refused before anything is made ──
  perform set_config('request.jwt.claims', owner1, true); select count(*) into n0 from public.properties; select count(*) into n1 from public.appraisal_views;
  begin execute  format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbone Street, Rbvale', '[{"legal_name":"Robin Rbowner"}]'); bad := bad || E'\n' || upper('a seller starting one') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller starting one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_home_agree(%L)', gen_random_uuid()); bad := bad || E'\n' || upper('a seller going on to an agreement') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller going on to an agreement') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', agent, true);
  begin execute  'select public.agent_home_start(null, null, ''1 Rbone Street, Rbvale'', false, ''[{"legal_name":"Robin Rbowner"}]'')'; bad := bad || E'\n' || upper('no key') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no key') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbone Street, Rbvale', '[]'); bad := bad || E'\n' || upper('nobody') || ' WAS ALLOWED'; exception when others then if position('full legal name' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_home_start(%L, null, %L, false, null)', gen_random_uuid(), '1 Rbone Street, Rbvale'); bad := bad || E'\n' || upper('no people at all') || ' WAS ALLOWED'; exception when others then if position('full legal name' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no people at all') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbone Street, Rbvale', '{}'); bad := bad || E'\n' || upper('people that aren''t a list') || ' WAS ALLOWED'; exception when others then if position('full legal name' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('people that aren''t a list') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbone Street, Rbvale', '[{"legal_name":"","email":"rb-x@example.com"}]'); bad := bad || E'\n' || upper('an email with no name') || ' WAS ALLOWED'; exception when others then if position('full legal name for rb-x' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an email with no name') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbone Street, Rbvale', '[{"legal_name":"Robin Rbowner","email":"robin@"}]'); bad := bad || E'\n' || upper('half an email') || ' WAS ALLOWED'; exception when others then if position('Check the email' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('half an email') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbone Street, Rbvale', '[{"legal_name":"Robin Rbowner"},{"legal_name":" robin  RBOWNER "}]'); bad := bad || E'\n' || upper('one person twice') || ' WAS ALLOWED'; exception when others then if position('twice' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one person twice') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbone Street, Rbvale', '[{"legal_name":"Robin Rbowner","email":"rb-owner@example.com"},{"legal_name":"Casey Rbother","email":"RB-owner@example.com"}]'); bad := bad || E'\n' || upper('one email for two') || ' WAS ALLOWED'; exception when others then if position('share an email' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one email for two') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), ' ', '[{"legal_name":"Robin Rbowner"}]'); bad := bad || E'\n' || upper('no address') || ' WAS ALLOWED'; exception when others then if position('Add the address' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no address') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_home_start(%L, %L, null, false, %L)', gen_random_uuid(), gen_random_uuid(), '[{"legal_name":"Robin Rbowner"}]'); bad := bad || E'\n' || upper('a home that isn''t there') || ' WAS ALLOWED'; exception when others then if position('isn''t on file' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a home that isn''t there') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_home_start(%L, null, %L, false, %L, %L)', gen_random_uuid(), '1 Rbone Street, Rbvale', '[{"legal_name":"Robin Rbowner"}]', gen_random_uuid()); bad := bad || E'\n' || upper('a template that isn''t there') || ' WAS ALLOWED'; exception when others then if position('template isn''t available' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a template that isn''t there') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce(( n0 = (select count(*) from public.properties) and n1 = (select count(*) from public.appraisal_views)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing was made'); end if;

  -- ── a new home ──
  insert into public.appraisal_templates (name, suburbs, setup, is_default) values ('RB words', array['Rbvale'], '{"v":1,"note":"Rb note.","method":"deadline","plan":"custom","header":"claude","headerOpt":{"bright":1},"home":{"on":true},"reviews":{"on":true},"prep":[{"what":"Rb paint"}]}', false) returning id into tp;
  j := public.agent_home_start(k, null, '  1  Rbone Street, Rbvale ', false, '[{"legal_name":"Robin Rbowner","email":"RB-Owner@example.com"},{"legal_name":"Casey Rbother"},{"legal_name":"","email":""}]', tp);
  pid := (j->>'property_id')::uuid; aid := (j->>'appraisal_id')::uuid; select * into v from public.appraisal_views where id = aid;
  if coalesce(( (select address = '1 Rbone Street, Rbvale' and not profile_only from public.properties where id = pid) and j->'there' = 'false'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the home, tidied'); end if;
  if coalesce(( (select string_agg(position || legal_name || role || email || source || name_from, '|' order by position) from public.property_people where property_id = pid) = '1Robin Rbownerownerrb-owner@example.comagentagent|2Casey Rbotherowneragentagent'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its owners, in order'); end if;
  if coalesce(( not exists (select 1 from public.agreements where property_id = pid) and (select stage = 'appraisal' or stage is null or stage not in ('agreement', 'signed') from public.properties where id = pid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no agreement'); end if;
  if coalesce(( v.status = 'draft' and v.setup @> jsonb_build_object('basic', true, 'market', true, 'extras', '[]'::jsonb, 'header', 'own', 'reviews', '{"on":false}'::jsonb, 'home', '{"on":false}'::jsonb) and v.setup->'extras' = '[]'::jsonb and v.sections = '[]'::jsonb and v.fields = '{}'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a short appraisal, page one only'); end if;
  if coalesce(( v.setup @> '{"note":"Rb note.","method":"deadline","plan":"custom","headerOpt":{"bright":1}}' and v.setup->'prep'->0->>'what' = 'Rb paint' and v.setup->'template'->>'id' = tp::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his template''s words kept for when he adds them'); end if;
  if coalesce(( not (v.setup ? 'inspected')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('how he inspected is asked'); end if;
  if coalesce(( public.agent_home_start(k, null, '1 Rbone Street, Rbvale', false, '[{"legal_name":"Robin Rbowner"}]', tp) = j and (select count(*) from public.appraisal_views where property_id = pid) = 1 and (select count(*) from public.property_people where property_id = pid) = 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same key gives the same answer'); end if;
  begin execute  format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), '1 rbone street, rbvale', '[{"legal_name":"Robin Rbowner"}]'); bad := bad || E'\n' || upper('the address again, typed') || ' WAS ALLOWED'; exception when others then if position('already on file' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the address again, typed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbone St, Rbvale', '[{"legal_name":"Robin Rbowner"}]'); bad := bad || E'\n' || upper('the address another way') || ' WAS ALLOWED'; exception when others then if position('It''s a different property' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the address another way') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  j2 := public.agent_home_start(gen_random_uuid(), null, '1 Rbone St, Rbvale', true, '[{"legal_name":"Pat Rbthird"}]'); if coalesce(( j2->>'property_id' <> pid::text and (select setup->'template'->>'id' from public.appraisal_views where id = (j2->>'appraisal_id')::uuid) is not distinct from (select id::text from public.appraisal_templates where is_default and archived_at is null order by created_at limit 1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a different property'); end if;

  -- ── what it asks: nothing until he adds them ──
  d0 := public.ask_defaults(); if coalesce(( public.ask_for(v)->>'mode' = 'none' and public.ask_for(v) - 'mode' = d0 - 'mode'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing asked'); end if;
  v.setup := v.setup || '{"extras":["ask"]}'; if coalesce(( public.ask_for(v) = d0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('added: his usual ones'); end if;
  v.asks := public.ask_set(d0) || '{"mode":"none"}'; if coalesce(( public.ask_for(v) = public.ask_set(v.asks)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('added, with his own'); end if; v.asks := public.ask_set(d0);
  v.setup := v.setup || '{"extras":["up"]}'; if coalesce(( public.ask_for(v)->>'mode' = 'none' and public.ask_for(v)->'qs' = public.ask_set(d0)->'qs'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('taken off again: nothing, his own kept underneath'); end if;
  v.setup := v.setup - 'extras'; v.asks := null; if coalesce(( public.ask_for(v)->>'mode' = 'none'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a basic one from before'); end if; v.setup := v.setup - 'basic'; if coalesce(( public.ask_for(v) = d0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a full one'); end if;

  -- ── the home again: the one he was part way through, and its owners ──
  j2 := public.agent_home_start(gen_random_uuid(), pid, null, false, '[{"legal_name":"robin rbowner"},{"legal_name":"Casey Rbother","email":"rb-other@example.com","phone":"021 000 111"},{"legal_name":"Alex Rbfourth"}]');
  if coalesce(( j2->>'appraisal_id' = aid::text and j2->'there' = 'true'::jsonb and (select count(*) from public.appraisal_views where property_id = pid) = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same appraisal'); end if;
  if coalesce(( (select string_agg(position || legal_name || email || phone, '|' order by position) from public.property_people where property_id = pid) = '1Robin Rbownerrb-owner@example.com|2Casey Rbotherrb-other@example.com021 000 111|3Alex Rbfourth'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody twice, an empty email filled, a name kept as it is written'); end if;
  j2 := public.agent_home_start(gen_random_uuid(), pid, null, false, '[]'); if coalesce(( j2->>'appraisal_id' = aid::text and (select count(*) from public.property_people where property_id = pid) = 3), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('with nobody typed, its owners are there'); end if;
  begin execute  format('select public.agent_home_start(%L, %L, null, false, %L)', gen_random_uuid(), pid, '[{"legal_name":"Robin Rbowner","email":"rb-new@example.com"},{"legal_name":"Casey Rbother"},{"legal_name":"Alex Rbfourth"}]'); bad := bad || E'\n' || upper('a different email for one of them') || ' WAS ALLOWED'; exception when others then if position('different email for Robin Rbowner' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a different email for one of them') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_home_start(%L, %L, null, false, %L)', gen_random_uuid(), pid, '[{"legal_name":"Morgan Rbnew","email":"rb-owner@example.com"}]'); bad := bad || E'\n' || upper('someone else with that email') || ' WAS ALLOWED'; exception when others then if position('Robin Rbowner is on this home''s file with that email' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone else with that email') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_home_start(%L, %L, null, false, %L)', gen_random_uuid(), pid, '[{"legal_name":"Robin Rbowner"},{"legal_name":"Casey Rbother"}]'); bad := bad || E'\n' || upper('an owner on file left off') || ' WAS ALLOWED'; exception when others then if position('Alex Rbfourth is on this home''s file as an owner' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an owner on file left off') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce(( (select count(*) = 3 and bool_and(role = 'owner') from public.property_people where property_id = pid) and (select count(*) from public.appraisal_views where property_id = pid) = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and nothing was changed by any of it'); end if;
  j2 := public.agent_home_start(gen_random_uuid(), pid, null, false, '[{"legal_name":"Robin James Rbowner","email":"rb-owner@example.com"},{"legal_name":"Casey Rbother"},{"legal_name":"Alex Lee Rbfourth"}]');
  if coalesce(( (select string_agg(legal_name, '|' order by position) from public.property_people where property_id = pid) = 'Robin James Rbowner|Casey Rbother|Alex Lee Rbfourth'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same people, their full names put right'); end if;
  j2 := public.agent_home_start(gen_random_uuid(), null, '2 Rbone Street, Rbvale', false, '[{"legal_name":"John Alan Rbson"},{"legal_name":"John Brian Rbson"}]');
  if coalesce(( (select string_agg(legal_name, '|' order by position) from public.property_people where property_id = (j2->>'property_id')::uuid) = 'John Alan Rbson|John Brian Rbson'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('two people with much the same name stay two'); end if;
  j2 := public.agent_home_start(gen_random_uuid(), pid, null, false, null, null, true); a2 := (j2->>'appraisal_id')::uuid; if coalesce(( a2 <> aid and j2->'there' = 'false'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another, when he asks for one'); end if;
  delete from public.appraisal_views where id = a2;
  insert into public.properties (address) values ('3 Rbone Street, Rbvale') returning id into p2;
  begin execute  format('select public.agent_home_start(%L, %L, null, false, %L)', gen_random_uuid(), p2, '[]'); bad := bad || E'\n' || upper('a home with no owner on file') || ' WAS ALLOWED'; exception when others then if position('full legal name' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a home with no owner on file') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  insert into public.appraisal_views (property_id, title, setup) values (p2, 'RB full', '{"v":1}') returning id into a2;
  j2 := public.agent_home_start(gen_random_uuid(), p2, null, false, '[{"legal_name":"Kim Rbfull"}]'); if coalesce(( j2->>'appraisal_id' = a2::text and (select setup = '{"v":1}' from public.appraisal_views where id = a2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a full one already begun is carried on with, and left as it is'); end if;
  update public.properties set cycle_at = clock_timestamp() + interval '1 second' where id = p2;
  j2 := public.agent_home_start(gen_random_uuid(), p2, null, false, '[{"legal_name":"Kim Rbfull"}]'); if coalesce(( j2->>'appraisal_id' <> a2::text and j2->'there' = 'false'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one from before the home changed hands isn''t'); end if;
  -- begun before, and sent since: it can't go on to an agreement, so it isn't the one he is given either
  delete from public.appraisal_views where id = (j2->>'appraisal_id')::uuid; update public.properties set cycle_at = clock_timestamp() - interval '1 second' where id = p2; update public.appraisal_views set created_at = now() - interval '2 days' where id = a2;
  insert into public.appraisal_snapshots (appraisal_id, chain_id, version, property_id, content, recipients, sent_at, sent_by, seal_sha256) values (a2, a2, 1, p2, '{"valid_until":"2999-01-01"}', '[{"name":"Kim Rbfull","email":"rb-kim@example.com"}]', clock_timestamp(), 'rbo-agent@example.com', repeat('0', 64));
  j2 := public.agent_home_start(gen_random_uuid(), p2, null, false, '[{"legal_name":"Kim Rbfull"}]'); if coalesce(( j2->>'appraisal_id' <> a2::text and j2->'there' = 'false'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor one sent since, when it was begun before'); end if;
  begin execute  format('select public.agent_home_agree(%L)', a2); bad := bad || E'\n' || upper('nor can it go on to an agreement') || ' WAS ALLOWED'; exception when others then if position('before the home changed hands' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor can it go on to an agreement') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── on to the agreement ──
  insert into public.signup_settings (id, usual) values (true, '{"aboveType":"whole","pct":"9.9","min":"1111"}') on conflict (id) do update set usual = excluded.usual;
  update public.properties set title_ref = 'RB12/34', ownership = '{"capacity":"joint"}', disclosures = '{"hazards":"no","work":"yes"}' where id = pid;
  j := public.agent_home_agree(aid); ag := (j->>'agreement_id')::uuid; select config, answers into cfg, ans from public.agreements where id = ag;
  if coalesce(( (select property_id = pid and status = 'draft' and address = '1 Rbone Street, Rbvale' and sent_at is null and signed_at is null from public.agreements where id = ag) and j->>'property_id' = pid::text and j->>'appraisal_id' = aid::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a draft on the home'); end if;
  if coalesce(( cfg @> jsonb_build_object('appr', 'pending', 'mktMode', 'later', 'aml', 'Manual', 'approach', 'invited', 'title', 'RB12/34', 'quick', jsonb_build_object('v', 2, 'appraisal', aid))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('how it starts'); end if;
  if coalesce(( not (cfg ?| array['pct', 'min', 'aboveType', 'fixed', 'by'])), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his fee isn''t on it, his usual one or any other'); end if;
  if coalesce(( ans @> '{"capacity":"joint","hazards":"no"}' and not (ans ?| array['work', 'wt', 'meth', 'def', 'titleOk', 'guide', 'acks'])), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what the file says is on it, and nothing that only the sellers can say'); end if;
  if coalesce(( (select string_agg(position || legal_name || email || (signed_at is null), '|' order by position) from public.agreement_people where agreement_id = ag) = '1Robin James Rbownerrb-owner@example.comtrue|2Casey Rbotherrb-other@example.comtrue|3Alex Lee Rbfourthtrue'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owners, in order, none signed'); end if;
  if coalesce(( (select string_agg(legal_name || email || role || name_from, '|' order by position) from public.property_people where property_id = pid) = 'Robin James Rbownerrb-owner@example.comowneragreement|Casey Rbotherrb-other@example.comowneragreement|Alex Lee Rbfourthowneragreement'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the home''s file is as it was'); end if;
  if coalesce(( (select string_agg(kind || (detail->>'via'), ',') from public.agreement_events where agreement_id = ag) = 'createdquick listing'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one line in its history'); end if;
  if coalesce(( public.agent_home_agree(aid) = j and (select count(*) from public.agreements where property_id = pid) = 1 and (select count(*) from public.agreement_people where agreement_id = ag) = 3 and (select count(*) from public.agreement_events where agreement_id = ag) = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('tapped again: the same one, and nothing said twice'); end if;
  update public.agreements set config = config || '{"pct":"8.8","ask":"640000"}', answers = answers || '{"work":"no"}' where id = ag; update public.agreement_people set email = 'rb-casey@example.com' where agreement_id = ag and position = 2;
  perform public.agent_home_agree(aid); if coalesce(( (select config @> '{"pct":"8.8","ask":"640000"}' and answers @> '{"work":"no"}' from public.agreements where id = ag) and (select email from public.agreement_people where agreement_id = ag and position = 2) = 'rb-casey@example.com' and (select count(*) from public.agreement_people where agreement_id = ag) = 3), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what he typed is still there'); end if;
  perform set_config('request.jwt.claims', agent, true); j2 := public.agent_home_start(gen_random_uuid(), pid, null, false, null, null, true); a2 := (j2->>'appraisal_id')::uuid; j2 := public.agent_home_agree(a2);
  if coalesce(( j2->>'agreement_id' = ag::text and (select config->'quick' = jsonb_build_object('v', 2, 'appraisal', a2) and config->>'pct' = '8.8' from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('from another appraisal of the home: the same draft, now going by that one'); end if;
  update public.agreements set config = jsonb_set(config, '{quick}', '{"v":2,"appraisal":"x","mk":true,"later":true}') where id = ag; perform public.agent_home_agree(a2); if coalesce(( (select config->'quick' = jsonb_build_object('v', 2, 'appraisal', a2, 'mk', true) from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('"agree marketing later" is remembered, and "give it later" was about the one before'); end if;
  update public.agreements set config = config - 'quick' where id = ag; perform public.agent_home_agree(aid); if coalesce(( (select config->'quick' = jsonb_build_object('v', 2, 'appraisal', aid, 'mk', true) from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a draft begun another way has its own answer about the marketing'); end if;
  update public.agreements set config = jsonb_set(config, '{quick}', jsonb_build_object('v', 2, 'appraisal', a2)) where id = ag;
  update public.agreements set config = jsonb_set(config, '{quick,v}', '1') where id = ag; perform public.agent_home_agree(aid); if coalesce(( (select config->'quick' = jsonb_build_object('v', 1, 'appraisal', aid) from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one the quick listing began keeps how it began'); end if;
  update public.agreements set status = 'sent' where id = ag; begin execute  format('select public.agent_home_agree(%L)', aid); bad := bad || E'\n' || upper('one already with them') || ' WAS ALLOWED'; exception when others then if position('already with them to sign' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one already with them') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  insert into public.appraisal_views (title, setup) values ('RB no home', '{"v":1}') returning id into a2; begin execute  format('select public.agent_home_agree(%L)', a2); bad := bad || E'\n' || upper('an appraisal with no home') || ' WAS ALLOWED'; exception when others then if position('Choose the home' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an appraisal with no home') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('select public.agent_home_agree(%L)', gen_random_uuid()); bad := bad || E'\n' || upper('one that isn''t there') || ' WAS ALLOWED'; exception when others then if position('isn''t on file' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one that isn''t there') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  insert into public.properties (address) values ('4 Rbone Street, Rbvale') returning id into p2; insert into public.appraisal_views (property_id, title, setup) values (p2, 'RB full', '{"v":1}') returning id into a2; begin execute  format('select public.agent_home_agree(%L)', a2); bad := bad || E'\n' || upper('a home with no owner') || ' WAS ALLOWED'; exception when others then if position('full legal name' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a home with no owner') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── the package coming across by itself never puts old details back on the home's file ──
  insert into public.properties (address, title_ref, owners_on_title) values ('7 Rbone Street, Rbvale', 'RB1/1', 'Bo Rbold') returning id into p2; insert into public.property_people (property_id, position, legal_name) values (p2, 1, 'Bo Rbpack'); insert into public.appraisal_views (property_id, title, setup) values (p2, 'RB pack', '{"v":1}') returning id into a2;
  ag := (public.agent_home_agree(a2)->>'agreement_id')::uuid; update public.properties set title_ref = 'RB2/2', owners_on_title = 'Bo Rbpack' where id = p2;
  -- as the page saves it: its price, its schedule and how it is signed go on in the same save
  j2 := public.agent_agreement_keep(ag, (select updated_at from public.agreements where id = ag), (select config || jsonb_build_object('campaign', '{"pkg":"digital"}'::jsonb, 'mktMode', 'build', 'pkg', 'Campaign|10000', 'schedule', null, 'custom', '', 'sign', 'On screen', 'quick', config->'quick' || '{"mk":"camp"}') from public.agreements where id = ag), (select answers from public.agreements where id = ag));
  if coalesce(( j2->'ok' = 'true'::jsonb and (select config->'campaign'->>'pkg' = 'digital' and config->>'title' = 'RB1/1' and config->>'owners' = 'Bo Rbold' from public.agreements where id = ag) and (select title_ref = 'RB2/2' and owners_on_title = 'Bo Rbpack' and stage = 'agreement' from public.properties where id = p2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the package is on it, and the file keeps what was put right'); end if;
  update public.agreements set config = config || '{"title":"RB3/3"}' where id = ag; if coalesce(( (select title_ref = 'RB3/3' from public.properties where id = p2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what he then types on it still goes to the file'); end if;
  update public.properties set title_ref = 'RB4/4' where id = p2; update public.agreements set config = jsonb_set(config, '{quick}', (config->'quick') - 'mk') || '{"mktMode":"later"}' where id = ag; update public.properties set title_ref = 'RB5/5' where id = p2;
  update public.agreements set config = config || jsonb_build_object('title', 'RB6/6', 'mktMode', 'build', 'quick', config->'quick' || '{"mk":"camp"}') where id = ag; if coalesce(( (select title_ref = 'RB6/6' from public.properties where id = p2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and so does anything that comes with the package'); end if;

  -- ── never out without its fee, and only one begun this way is asked ──
  if coalesce(( not has_function_privilege('anon', 'public.agreement_fee_first()', 'execute') and not has_function_privilege('authenticated', 'public.agreement_fee_first()', 'execute')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the fee check is nobody''s to call'); end if;
  insert into public.properties (address) values ('5 Rbone Street, Rbvale') returning id into p2; insert into public.property_people (property_id, position, legal_name, email) values (p2, 1, 'Ash Rbfee', 'rb-ash@example.com'); insert into public.appraisal_views (property_id, title, setup) values (p2, 'RB quote', '{"v":1}') returning id into a2;
  ag := (public.agent_home_agree(a2)->>'agreement_id')::uuid;
  begin execute  format('select public.agent_send_to_lawyer(%L, %L, %L, %L)', ag, 'Rb Lawyer', '', 'rb-lawyer@example.com'); bad := bad || E'\n' || upper('to a lawyer with no fee') || ' WAS ALLOWED'; exception when others then if position('Proceed to quote' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('to a lawyer with no fee') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('update public.agreements set status = ''sent'' where id = %L', ag); bad := bad || E'\n' || upper('to their phones with no fee') || ' WAS ALLOWED'; exception when others then if position('Proceed to quote' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('to their phones with no fee') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('update public.agreements set status = ''signed'' where id = %L', ag); bad := bad || E'\n' || upper('signed with no fee') || ' WAS ALLOWED'; exception when others then if position('Proceed to quote' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('signed with no fee') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.agreements set config = config || '{"aboveType":"whole","min":"1111"}' where id = ag; begin execute  format('update public.agreements set status = ''sent'' where id = %L', ag); bad := bad || E'\n' || upper('with only part of one') || ' WAS ALLOWED'; exception when others then if position('Proceed to quote' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('with only part of one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce(( (select status = 'draft' from public.agreements where id = ag) and not exists (select 1 from public.lawyer_links where agreement_id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('still a draft, and with no lawyer'); end if;
  update public.agreements set config = config || '{"pct":"8.8"}' where id = ag; update public.agreements set status = 'parked' where id = ag; if coalesce(( (select status = 'parked' from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('with its fee it goes'); end if;
  update public.agreements set config = config - 'pct' where id = ag; update public.agreements set status = 'sent' where id = ag; if coalesce(( (select status = 'sent' from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one already out is not asked again'); end if;
  insert into public.agreements (property_id, address, status, config) values (p2, '5 Rbone Street, Rbvale', 'draft', '{"quick":{"v":1}}') returning id into ag; update public.agreements set status = 'sent' where id = ag;
  insert into public.agreements (property_id, address, status, config) values (p2, '5 Rbone Street, Rbvale', 'draft', '{}') returning id into ag; update public.agreements set status = 'sent' where id = ag; if coalesce(( (select status = 'sent' from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor one begun another way'); end if;

  -- ── owners who share an email or a name, or have no name yet: said, never left off ──
  insert into public.properties (address) values ('6 Rbone Street, Rbvale') returning id into p2; insert into public.appraisal_views (property_id, title, setup) values (p2, 'RB pair', '{"v":1}') returning id into a2;
  insert into public.property_people (property_id, position, legal_name, email) values (p2, 1, 'Jo Rbpair', 'rb-pair@example.com'), (p2, 2, 'Lee Rbpair', 'rb-pair@example.com');
  begin execute  format('select public.agent_home_agree(%L)', a2); bad := bad || E'\n' || upper('two owners, one email') || ' WAS ALLOWED'; exception when others then if position('Jo Rbpair and Lee Rbpair share an email' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('two owners, one email') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; if coalesce(( not exists (select 1 from public.agreements where property_id = p2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and no agreement'); end if;
  update public.property_people set email = '' where property_id = p2 and position = 2; ag := (public.agent_home_agree(a2)->>'agreement_id')::uuid; if coalesce(( (select string_agg(legal_name || email, '|' order by position) from public.agreement_people where agreement_id = ag) = 'Jo Rbpairrb-pair@example.com|Lee Rbpair'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('put right, both are on it'); end if;
  insert into public.property_people (property_id, position, legal_name, email) values (p2, 3, 'Kit Rbpair', 'RB-pair@example.com'); begin execute  format('select public.agent_home_agree(%L)', a2); bad := bad || E'\n' || upper('one added later with the same email') || ' WAS ALLOWED'; exception when others then if position('share an email' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one added later with the same email') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.property_people set legal_name = '', email = 'rb-kit@example.com' where property_id = p2 and position = 3; begin execute  format('select public.agent_home_agree(%L)', a2); bad := bad || E'\n' || upper('an owner with an email and no name') || ' WAS ALLOWED'; exception when others then if position('full legal name for rb-kit@example.com' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an owner with an email and no name') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.property_people set email = '', pref_name = 'Kit' where property_id = p2 and position = 3; begin execute  format('select public.agent_home_agree(%L)', a2); bad := bad || E'\n' || upper('or with only what they go by') || ' WAS ALLOWED'; exception when others then if position('full legal name for Kit' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('or with only what they go by') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.property_people set role = 'former' where property_id = p2 and position = 3; if coalesce(( public.agent_home_agree(a2)->>'agreement_id' = ag::text and (select count(*) from public.agreement_people where agreement_id = ag) = 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not when they aren''t an owner'); end if;
  update public.agreement_people set legal_name = 'Jo Alex Rbpair' where agreement_id = ag and position = 1; if coalesce(( public.agent_home_agree(a2)->>'agreement_id' = ag::text and (select count(*) from public.agreement_people where agreement_id = ag) = 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same person, their name written in full on the agreement'); end if;
  -- already on the draft by email alone: never left without a name, because only people with one are asked to sign
  insert into public.agreement_people (agreement_id, position, legal_name, email) values (ag, 3, '', 'rb-noname@example.com'); insert into public.property_people (property_id, position, legal_name, email) select p2, 8, '', 'rb-noname@example.com' where not exists (select 1 from public.property_people where property_id = p2 and email = 'rb-noname@example.com');
  update public.property_people set role = 'owner' where property_id = p2 and email = 'rb-noname@example.com'; begin execute  format('select public.agent_home_agree(%L)', a2); bad := bad || E'\n' || upper('no name in either place') || ' WAS ALLOWED'; exception when others then if position('full legal name for rb-noname@example.com' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no name in either place') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.agreement_people set pref_name = 'Old', phone = '021 000 001' where agreement_id = ag and position = 3;
  update public.property_people set legal_name = 'Noa Rbpair', pref_name = 'Noa', phone = '021 000 002' where property_id = p2 and email = 'rb-noname@example.com'; perform public.agent_home_agree(a2);
  if coalesce(( (select string_agg(legal_name, '|' order by position) from public.agreement_people where agreement_id = ag) = 'Jo Alex Rbpair|Lee Rbpair|Noa Rbpair' and (select count(*) from public.property_people where property_id = p2 and email = 'rb-noname@example.com') = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('named since on the home''s file: the name goes on the agreement'); end if;
  if coalesce(( (select pref_name || phone from public.property_people where property_id = p2 and email = 'rb-noname@example.com') = 'Noa021 000 002' and (select pref_name || phone from public.agreement_people where agreement_id = ag and position = 3) = 'Noa021 000 002'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and what the file calls them, and their phone, are as they were'); end if;
  insert into public.property_people (property_id, position, legal_name, pref_name, email) values (p2, 9, '', 'Sol', 'rb-pair@example.com'); begin execute  format('select public.agent_home_agree(%L)', a2); bad := bad || E'\n' || upper('no name, and the email of one who is on it') || ' WAS ALLOWED'; exception when others then if position('full legal name for rb-pair@example.com' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no name, and the email of one who is on it') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;


  -- ── sent with its questions taken off: it goes saying nothing is asked ──
  insert into public.appraisal_views (property_id, title, setup, asks, sections) values (p2, 'RB sent', '{"v":1,"basic":true,"extras":["up"],"noSales":"None near."}', public.ask_set(public.ask_defaults()), '[{"type":"para","text":"Inspected in person."},{"type":"para","text":"None near."}]') returning id into a2;
  update public.appraisal_views set setup = setup || '{"inspected":"person"}' where id = a2; perform set_config('app.appraisal_send', 'on', true); update public.appraisal_views set status = 'sent' where id = a2; perform set_config('app.appraisal_send', '', true);
  if coalesce(( (select asks->>'mode' = 'none' from public.appraisal_views where id = a2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing is asked on the sent one'); end if;
  insert into public.appraisal_views (property_id, title, setup, asks, sections) values (p2, 'RB sent', '{"v":1,"basic":true,"extras":["ask"],"noSales":"None near."}', public.ask_set(public.ask_defaults()), '[{"type":"para","text":"Inspected in person."},{"type":"para","text":"None near."}]') returning id into a2;
  update public.appraisal_views set setup = setup || '{"inspected":"person"}' where id = a2; perform set_config('app.appraisal_send', 'on', true); update public.appraisal_views set status = 'sent' where id = a2; perform set_config('app.appraisal_send', '', true);
  if coalesce(( (select asks->>'mode' is not distinct from public.ask_defaults()->>'mode' from public.appraisal_views where id = a2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and his are, on one that has them'); end if;

  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
