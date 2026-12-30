-- Rollback test for migration 122 (the quick listing). tests/quick-listing-rollback.js puts the whole migration inside the block, so one statement applies
-- it, runs the checks and then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented homes, people and figures only; no email.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; j2 jsonb; td date := (now() at time zone 'Pacific/Auckland')::date; pid uuid; aid uuid; ag uuid; sid uuid; sale uuid; k uuid; n int; n0 int; cfg jsonb; ans jsonb; k0 text;
  agent text; owner1 text; b_agr text; b_sig text; b_snaps text; b_views text; b_funcs text; b_trg text; b_pol text; b_tab text; b_people text; b_acl text; u2 uuid := gen_random_uuid(); p1 uuid; p2 uuid; kk uuid := gen_random_uuid(); had jsonb;
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e7', 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  select usual into had from public.signup_settings limit 1;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_agr from public.agreements q; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_sig from public.signatures q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_people from public.agreement_people q; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_snaps from public.appraisal_snapshots q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_views from public.appraisal_views q;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('appraisal_snapshot_build', 'vendor_set_legal', 'vendor_send_to_lawyer', 'vendor_upsert_person');
  select string_agg(p.oid::text || p.proowner::text || p.prosecdef::text || coalesce(p.proconfig::text, '') || coalesce(p.proacl::text, ''), ',' order by p.oid) into b_acl from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('vendor_set_legal', 'vendor_send_to_lawyer', 'vendor_upsert_person');
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into b_trg from pg_trigger where not tgisinternal; select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) into b_pol from pg_policies q where schemaname = 'public';
  select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) into b_tab from information_schema.columns c where c.table_schema = 'public';

set local lock_timeout = '5s';
do $x$ begin
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '32f447e76cb50fd0c7611b51993b128b' then
    raise exception 'appraisal_snapshot_build has changed since 122 was written. Bring its new lines in first'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.agent_appraisal_create(uuid,text,text,boolean,uuid)'::regprocedure)) <> 'c69dfc94eb6b44ed9b4a11dd43d80715' then
    raise exception 'agent_appraisal_create has changed since 122 was written. Read it again first'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.vendor_set_legal(uuid,text)'::regprocedure)) <> 'a537585004acc7c0f2433ed2c444f39f'
    or md5((select prosrc from pg_proc where oid = 'public.vendor_send_to_lawyer(uuid,text,text,text)'::regprocedure)) <> '46c91061383047ff376af37117b9f500'
    or md5((select prosrc from pg_proc where oid = 'public.vendor_send_to_lawyer(uuid,text,text,text,text)'::regprocedure)) <> '95e46cbe825c67c65b60cfb5b58491c6'
    or md5((select prosrc from pg_proc where oid = 'public.vendor_upsert_person(uuid,uuid,text,text,text,text)'::regprocedure)) <> '29cf1a0b43f7ae3709499ca3ffa1d1b1' then
    raise exception 'vendor_set_legal, vendor_send_to_lawyer or vendor_upsert_person has changed since 122 was written. Bring its new lines in first'; end if;
end $x$;

do $x$ declare d text; a text := 'if coalesce(r.setup->>''v'', '''') <> '''' and not exists (select 1 from jsonb_array_elements(secs) s where s->>''type'' = ''closer'') then'; begin
  d := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception '122: appraisal_snapshot_build isn''t as expected'; end if;
  execute replace(d, a, 'if coalesce(r.setup->>''v'', '''') <> '''' and r.setup->''basic'' is distinct from ''true''::jsonb and not exists (select 1 from jsonb_array_elements(secs) s where s->>''type'' = ''closer'') then');
end $x$;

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

create function public.appraisal_basic_ready() returns trigger language plpgsql security definer set search_path = public as $$
declare saw text := new.setup->>'inspected'; none text := btrim(regexp_replace(coalesce(new.setup->>'noSales', ''), '\s+', ' ', 'g')); said jsonb := case when jsonb_typeof(new.sections) = 'array' then new.sections else '[]'::jsonb end;
begin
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

create function public.agent_quick_list(p_key uuid, p_property uuid, p_address text, p_different boolean, p_people jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare me text := lower(coalesce(auth.jwt()->>'email', 'agent')); addr text := btrim(regexp_replace(coalesce(p_address, ''), '\s+', ' ', 'g')); pid uuid := p_property; pr public.properties; ag public.agreements; x jsonb; r public.agreement_people; o public.agreement_people;
  who jsonb := '[]'::jsonb; nm text; em text; j jsonb; aid uuid; snap public.appraisal_snapshots; sent jsonb; gid uuid; fee jsonb := '{}'::jsonb; ans jsonb; made boolean := false; pos int; today date := (now() at time zone 'Pacific/Auckland')::date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_key is null then raise exception 'That couldn''t be read. Open List a home again'; end if;
  perform pg_advisory_xact_lock(hashtext('quick list ' || p_key::text));
  select e.detail->'answer' into j from public.agreement_events e where e.kind in ('created', 'quick_list') and e.detail->>'key' = p_key::text order by e.id limit 1;
  if j is not null then return j; end if;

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
    select a.id into gid from public.agreements a where a.property_id = pid and a.status = 'draft' and public.timeline_in_cycle(pid, a.created_at) order by a.created_at desc limit 1;
    if gid is not null then perform 1 from public.agreements where id = gid for update; perform 1 from public.agreement_people where agreement_id = gid order by id for update; end if;
    select * into pr from public.properties where id = pid for update; if not found then raise exception 'That home isn''t on file any more. Choose it again'; end if;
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
    select s.* into snap from public.appraisal_snapshots s where s.property_id = pid and public.timeline_in_cycle(pid, s.sent_at) and not public.appraisal_withdrawn(s.id)
        and not exists (select 1 from public.record_shelf h where h.kind = 'appraisal' and h.record_id = s.appraisal_id) order by s.sent_at desc limit 1;
    if snap.id is not null and (snap.content->>'valid_until') is not null and snap.content->>'valid_until' >= to_char(today, 'YYYY-MM-DD') then
      aid := snap.appraisal_id; sent := jsonb_build_object('snapshot_id', snap.id, 'chain_id', snap.chain_id, 'version', snap.version, 'sent_at', snap.sent_at); end if;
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
    select jsonb_strip_nulls(jsonb_build_object('aboveType', 'whole', 'pct', nullif(btrim(coalesce(s.usual->>'pct', '')), ''), 'min', nullif(btrim(coalesce(s.usual->>'min', '')), ''))) into fee from public.signup_settings s limit 1;
    if fee is null or not (fee ? 'pct') then fee := '{}'::jsonb; end if;
    ans := coalesce(public.pick(pr.ownership, array['capacity', 'entity']), '{}'::jsonb) || coalesce(pr.description, '{}'::jsonb) || coalesce(public.pick(pr.disclosures, array['hazards', 'hazOther']), '{}'::jsonb);
    insert into public.agreements (property_id, address, status, config, answers) values (pid, pr.address, 'draft',
      jsonb_build_object('appr', 'pending', 'mktMode', 'later', 'pkg', 'Later|0', 'aml', 'Manual', 'approach', 'invited', 'title', coalesce(pr.title_ref, ''), 'owners', coalesce(pr.owners_on_title, ''), 'quick', jsonb_build_object('v', 1, 'appraisal', aid)) || fee, ans) returning * into ag;
    made := true;
  elsif ag.config->'quick'->>'appraisal' is distinct from aid::text then
    update public.agreements set config = coalesce(config, '{}'::jsonb) || jsonb_build_object('quick', jsonb_build_object('v', 1, 'appraisal', aid)) where id = ag.id;
  end if;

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

  -- ── what it leaves alone ──
  if coalesce(( b_agr = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.agreements q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no agreement changed'); end if;
  if coalesce(( b_people = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.agreement_people q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no person on an agreement changed'); end if;
  if coalesce(( b_sig = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no signature changed'); end if;
  if coalesce(( b_snaps = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_snapshots q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no sent copy changed'); end if;
  if coalesce(( b_views = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_views q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no appraisal changed'); end if;
  if coalesce(( b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('appraisal_snapshot_build', 'vendor_set_legal', 'vendor_send_to_lawyer', 'vendor_upsert_person', 'agent_quick_list', 'appraisal_basic_ready'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no other function changed'); end if;
  if coalesce(( b_acl = (select string_agg(p.oid::text || p.proowner::text || p.prosecdef::text || coalesce(p.proconfig::text, '') || coalesce(p.proacl::text, ''), ',' order by p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('vendor_set_legal', 'vendor_send_to_lawyer', 'vendor_upsert_person'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owners'' own functions run for the same people, the same way'); end if;
  if coalesce(( b_trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal and tgname <> 'appraisal_views_basic')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no other trigger changed, the ones on signed records among them'); end if;
  if coalesce(( b_pol = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) from pg_policies q where schemaname = 'public')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no policy changed'); end if;
  if coalesce(( b_tab = (select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) from information_schema.columns c where c.table_schema = 'public')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no table and no column added'); end if;
  if coalesce(( not has_function_privilege('anon', 'public.agent_quick_list(uuid,uuid,text,boolean,jsonb)', 'execute') and has_function_privilege('authenticated', 'public.agent_quick_list(uuid,uuid,text,boolean,jsonb)', 'execute')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody signed out can call it'); end if;
  if coalesce(( (select prosecdef and proconfig = array['search_path=public'] from pg_proc where proname = 'agent_quick_list')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('it runs as its owner, with its path set'); end if;

  -- ── who, and what is refused before anything is made ──
  perform set_config('request.jwt.claims', owner1, true); select count(*) into n0 from public.properties;
  begin execute  format('select public.agent_quick_list(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbquick Street, Rbvale', '[{"legal_name":"Robin Rbowner"}]'); bad := bad || E'\n' || upper('a seller') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', agent, true);
  begin execute  'select public.agent_quick_list(null, null, ''1 Rbquick Street, Rbvale'', false, ''[{"legal_name":"Robin Rbowner"}]'')'; bad := bad || E'\n' || upper('no key') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no key') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_quick_list(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbquick Street, Rbvale', '[]'); bad := bad || E'\n' || upper('nobody') || ' WAS ALLOWED'; exception when others then if position('full legal name' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_quick_list(%L, null, %L, false, null)', gen_random_uuid(), '1 Rbquick Street, Rbvale'); bad := bad || E'\n' || upper('people that aren''t a list') || ' WAS ALLOWED'; exception when others then if position('full legal name' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('people that aren''t a list') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_quick_list(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbquick Street, Rbvale', '[{"legal_name":"","email":"rb-x@example.com"}]'); bad := bad || E'\n' || upper('an email with no name') || ' WAS ALLOWED'; exception when others then if position('full legal name for rb-x' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an email with no name') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_quick_list(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbquick Street, Rbvale', '[{"legal_name":"Robin Rbowner","email":"robin@"}]'); bad := bad || E'\n' || upper('half an email') || ' WAS ALLOWED'; exception when others then if position('Check the email' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('half an email') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_quick_list(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbquick Street, Rbvale', '[{"legal_name":"Robin Rbowner"},{"legal_name":" robin  RBOWNER "}]'); bad := bad || E'\n' || upper('one person twice') || ' WAS ALLOWED'; exception when others then if position('twice' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one person twice') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_quick_list(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbquick Street, Rbvale', '[{"legal_name":"Robin Rbowner","email":"rb-owner@example.com"},{"legal_name":"Casey Rbother","email":"RB-owner@example.com"}]'); bad := bad || E'\n' || upper('one email for two') || ' WAS ALLOWED'; exception when others then if position('share an email' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one email for two') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_quick_list(%L, null, %L, false, %L)', gen_random_uuid(), ' ', '[{"legal_name":"Robin Rbowner"}]'); bad := bad || E'\n' || upper('no address') || ' WAS ALLOWED'; exception when others then if position('Add the address' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no address') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_quick_list(%L, %L, null, false, %L)', gen_random_uuid(), gen_random_uuid(), '[{"legal_name":"Robin Rbowner"}]'); bad := bad || E'\n' || upper('a home that isn''t there') || ' WAS ALLOWED'; exception when others then if position('isn''t on file' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a home that isn''t there') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce(( n0 = (select count(*) from public.properties)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing was made'); end if;

  -- ── a new home, with his usual fee ──
  insert into public.signup_settings (id, usual) values (true, '{"aboveType":"whole","pct":"9.9","min":"1111"}') on conflict (id) do update set usual = excluded.usual;
  j := public.agent_quick_list(kk, null, '  1  Rbquick Street, Rbvale ', false, '[{"legal_name":"Robin Rbowner","email":"RB-Owner@example.com"},{"legal_name":"Casey Rbother"},{"legal_name":"","email":""}]');
  pid := (j->>'property_id')::uuid; ag := (j->>'agreement_id')::uuid; aid := (j->>'appraisal_id')::uuid; select config, answers into cfg, ans from public.agreements where id = ag;
  if coalesce(( (select address = '1 Rbquick Street, Rbvale' and not profile_only from public.properties where id = pid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the home, tidied'); end if;
  if coalesce(( (select property_id = pid and status = 'draft' and address = '1 Rbquick Street, Rbvale' and sent_at is null and signed_at is null from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its agreement is a draft on it'); end if;
  if coalesce(( cfg @> jsonb_build_object('appr', 'pending', 'mktMode', 'later', 'aml', 'Manual', 'approach', 'invited', 'aboveType', 'whole', 'pct', '9.9', 'min', '1111', 'quick', jsonb_build_object('v', 1, 'appraisal', aid))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('how it starts'); end if;
  if coalesce(( not (ans ?| array['work', 'wt', 'meth', 'def', 'titleOk', 'guide', 'acks']) and coalesce((select legal->>'choice' from public.agreements where id = ag), '') = '' and not (cfg ?| array['ask', 'apprUrl', 'apprHow'])), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing that only the sellers can say'); end if;
  if coalesce(( (select string_agg(position || legal_name || email || (signed_at is null), '|' order by position) from public.agreement_people where agreement_id = ag) = '1Robin Rbownerrb-owner@example.comtrue|2Casey Rbothertrue'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its people, in order, none signed'); end if;
  if coalesce(( (select string_agg(legal_name || role || email, '|' order by position) from public.property_people where property_id = pid) = 'Robin Rbownerownerrb-owner@example.com|Casey Rbotherowner'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('they are owners on the home'); end if;
  if coalesce(( (select property_id = pid and status = 'draft' and setup->'basic' = 'true'::jsonb and setup ? 'v' and not (setup ? 'inspected') and fields = '{}'::jsonb and sections = '[]'::jsonb from public.appraisal_views where id = aid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its appraisal is a basic draft on the home'); end if;
  if coalesce(( j->'appraisal_sent' = 'null'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no appraisal was sent before'); end if;
  if coalesce(( (select string_agg(kind || (detail->>'via'), ',') from public.agreement_events where agreement_id = ag) = 'createdquick listing'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one line in its history'); end if;
  if coalesce(( public.agent_quick_list(kk, null, '1 Rbquick Street, Rbvale', false, '[{"legal_name":"Robin Rbowner"}]') = j), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same key gives the same answer'); end if;
  if coalesce(( (select count(*) from public.agreements where property_id = pid) = 1 and (select count(*) from public.appraisal_views where property_id = pid) = 1 and (select count(*) from public.agreement_people where agreement_id = ag) = 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and makes nothing'); end if;
  begin execute  format('select public.agent_quick_list(%L, null, %L, false, %L)', gen_random_uuid(), '1 rbquick street, rbvale', '[{"legal_name":"Robin Rbowner"}]'); bad := bad || E'\n' || upper('the address again, typed') || ' WAS ALLOWED'; exception when others then if position('already on file' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the address again, typed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_quick_list(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbquick St, Rbvale', '[{"legal_name":"Robin Rbowner"}]'); bad := bad || E'\n' || upper('the address another way') || ' WAS ALLOWED'; exception when others then if position('It''s a different property' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the address another way') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  j2 := public.agent_quick_list(gen_random_uuid(), null, '1 Rbquick St, Rbvale', true, '[{"legal_name":"Pat Rbthird"}]');
  if coalesce(( j2->>'property_id' <> pid::text and (select count(*) from public.property_events where property_id = (j2->>'property_id')::uuid and kind = 'filed_as_different') = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a different property, and it says so'); end if;

  -- ── the home again, with its draft: used as it is ──
  update public.agreements set config = config || '{"pct":"8.8","ask":"640000"}', answers = answers || '{"work":"no"}' where id = ag;
  j2 := public.agent_quick_list(gen_random_uuid(), pid, null, false, '[{"legal_name":"robin rbowner","email":"rb-owner@example.com"},{"legal_name":"Casey Rbother","email":"rb-other@example.com"},{"legal_name":"Alex Rbfourth"}]');
  if coalesce(( j2->>'agreement_id' = ag::text and j2->>'appraisal_id' = aid::text and (select count(*) from public.agreements where property_id = pid) = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same agreement and appraisal'); end if;
  if coalesce(( (select config @> '{"pct":"8.8","ask":"640000"}' and answers @> '{"work":"no"}' from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what he typed is still there'); end if;
  if coalesce(( (select string_agg(position || legal_name || email, '|' order by position) from public.agreement_people where agreement_id = ag) = '1Robin Rbownerrb-owner@example.com|2Casey Rbotherrb-other@example.com|3Alex Rbfourth'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody twice, an empty email filled, the new one last'); end if;
  begin execute  format('select public.agent_quick_list(%L, %L, null, false, %L)', gen_random_uuid(), pid, '[{"legal_name":"Robin Rbowner","email":"rb-new@example.com"}]'); bad := bad || E'\n' || upper('a different email for someone there') || ' WAS ALLOWED'; exception when others then if position('different email for Robin' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a different email for someone there') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  select count(*) into n from public.agreement_people where agreement_id = ag;
  begin execute  format('select public.agent_quick_list(%L, %L, null, false, %L)', gen_random_uuid(), pid, '[{"legal_name":"Robin Rbowner"},{"legal_name":"Jo Rbnew"},{"legal_name":"Sam Rbdifferent","email":"RB-Other@example.com"}]'); bad := bad || E'\n' || upper('another name with an email somebody there has') || ' WAS ALLOWED'; exception when others then if position('Casey Rbother is already on this agreement with that email. Check the owners' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another name with an email somebody there has') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_quick_list(gen_random_uuid(), pid, null, false, '[{"legal_name":"Sam Rbdifferent","email":"rb-other@example.com"}]'); exception when others then get stacked diagnostics k0 = pg_exception_detail; if coalesce(( k0 = 'agreement ' || ag::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and it says which agreement, to open'); end if; end;
  if coalesce(( n = (select count(*) from public.agreement_people where agreement_id = ag) and (select legal_name = 'Casey Rbother' from public.agreement_people where agreement_id = ag and email = 'rb-other@example.com')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody added, nobody changed'); end if;
  begin update public.agreement_people set email = '' where agreement_id = ag and legal_name = 'Robin Rbowner';
    begin execute  format('select public.agent_quick_list(%L, %L, null, false, %L)', gen_random_uuid(), pid, '[{"legal_name":"Robin Rbowner","email":"rb-other@example.com"}]'); bad := bad || E'\n' || upper('somebody with no email yet, given another owner''s') || ' WAS ALLOWED'; exception when others then if position('Casey Rbother is already on this agreement with that email. Check the owners' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('somebody with no email yet, given another owner''s') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
    if coalesce(( (select count(distinct legal_name) from public.property_people where property_id = pid and legal_name in ('Robin Rbowner', 'Casey Rbother')) = 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and the home''s own file still names them both'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nNO EMAIL: ' || sqlerrm; end if; end;
  begin update public.agreement_people set legal_name = '' where agreement_id = ag and email = 'rb-other@example.com';
    begin execute  format('select public.agent_quick_list(%L, %L, null, false, %L)', gen_random_uuid(), pid, '[{"legal_name":"Sam Rbdifferent","email":"rb-other@example.com"}]'); bad := bad || E'\n' || upper('the same when that person has no name yet') || ' WAS ALLOWED'; exception when others then if position('Someone with no name yet is already on this agreement with that email' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same when that person has no name yet') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nNO NAME: ' || sqlerrm; end if; end;

  -- ── no usual fee in his settings ──
  update public.signup_settings set usual = '{"aboveType":"whole","min":"1111"}' where id; j2 := public.agent_quick_list(gen_random_uuid(), null, '2 Rbquick Street, Rbvale', false, '[{"legal_name":"Robin Rbowner"}]');
  if coalesce(( (select not (config ?| array['pct', 'min', 'flat', 'aboveType']) from public.agreements where id = (j2->>'agreement_id')::uuid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no fee is made up'); end if;

  -- ── a home on a lead, with things on its file ──
  perform set_config('app.lead_make', 'on', true); insert into public.properties (address, profile_only, title_ref, description, disclosures, ownership) values ('3 Rbquick Street, Rbvale', true, 'RB1/1', '{"pBed":"3","chattels":["Stove"]}', '{"work":"no","wt":"no","meth":"no","def":"no","hazards":["Dog"]}', '{"capacity":"Trustee","entity":"Rb Trust","titleOk":true}') returning id into k; perform set_config('app.lead_make', '', true);
  j2 := public.agent_quick_list(gen_random_uuid(), k, 'words that aren''t read', false, '[{"legal_name":"Robin Rbowner"}]');
  if coalesce(( j2->>'property_id' = k::text and not (select profile_only from public.properties where id = k) and (select address from public.agreements where id = (j2->>'agreement_id')::uuid) = '3 Rbquick Street, Rbvale'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the lead''s home becomes the file'); end if;
  if coalesce(( (select answers = '{"pBed":"3","chattels":["Stove"],"hazards":["Dog"],"capacity":"Trustee","entity":"Rb Trust"}'::jsonb and config->>'title' = 'RB1/1' from public.agreements where id = (j2->>'agreement_id')::uuid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its file''s facts come with it, what was disclosed doesn''t'); end if;

  -- ── giving the basic appraisal ──
  foreach k0 in array array['none', 'phone'] loop update public.appraisal_views set setup = setup || jsonb_build_object('inspected', k0), fields = '{"ranges":[{"key":"A","option":"Your home","low":600000,"high":660000}]}', sections = '[{"type":"para","text":"Hello"},{"type":"opinion"}]' where id = aid;
    begin execute  format('select public.agent_appraisal_send(%L, %L, %L, %L)', aid, array['rb-owner@example.com'], 'Your appraisal: RB', 'Hello [the appraisal link]'); bad := bad || E'\n' || upper('given without saying how he saw it: ' || k0) || ' WAS ALLOWED'; exception when others then if position('how you inspected' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('given without saying how he saw it: ' || k0) || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; end loop;
  update public.appraisal_views set setup = setup || '{"inspected":"video"}' where id = aid;
  begin execute  format('select public.agent_appraisal_send(%L, %L, %L, %L)', aid, array['rb-owner@example.com'], 'Your appraisal: RB', 'Hello [the appraisal link]'); bad := bad || E'\n' || upper('said in the set-up and not in the appraisal') || ' WAS ALLOWED'; exception when others then if position('doesn''t say how you inspected' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('said in the set-up and not in the appraisal') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.appraisal_views set sections = '[{"type":"para","text":"Hello"},{"type":"para","text":"Inspected by video link."},{"type":"opinion"}]' where id = aid;
  begin execute  format('select public.agent_appraisal_send(%L, %L, %L, %L)', aid, array['rb-owner@example.com'], 'Your appraisal: RB', 'Hello [the appraisal link]'); bad := bad || E'\n' || upper('no sale and no reason') || ' WAS ALLOWED'; exception when others then if position('no comparable sales' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no sale and no reason') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.appraisal_views set setup = setup || '{"noSales":"Nothing like it has sold in RB for two years."}' where id = aid;
  begin execute  format('select public.agent_appraisal_send(%L, %L, %L, %L)', aid, array['rb-owner@example.com'], 'Your appraisal: RB', 'Hello [the appraisal link]'); bad := bad || E'\n' || upper('a reason that isn''t in the appraisal') || ' WAS ALLOWED'; exception when others then if position('doesn''t say why' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a reason that isn''t in the appraisal') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin update public.appraisal_views set sections = sections || '[{"type":"para","text":"Nothing like it has sold in RB for two years."}]' where id = aid;
    if coalesce(( (public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'Your appraisal: RB', 'Hello [the appraisal link]')->>'version') = '1'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a reason, said: it goes'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nREASON: ' || sqlerrm; end if; end;
  insert into public.appraisal_comps (appraisal_id, position, status, address, price, shown) values (aid, 1, 'listed', '7 Rbquick Street', 610000, true), (aid, 2, 'sold', '8 Rbquick Street', 620000, false); update public.appraisal_views set setup = setup - 'noSales' where id = aid;
  begin execute  format('select public.agent_appraisal_send(%L, %L, %L, %L)', aid, array['rb-owner@example.com'], 'Your appraisal: RB', 'Hello [the appraisal link]'); bad := bad || E'\n' || upper('one for sale, and one sold but not shown') || ' WAS ALLOWED'; exception when others then if position('no comparable sales' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one for sale, and one sold but not shown') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.appraisal_comps set shown = true where appraisal_id = aid; j2 := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'Your appraisal: RB', 'Hello [the appraisal link]'); sid := (j2->>'snapshot_id')::uuid;
  if coalesce(( (select status = 'sent' from public.appraisal_views where id = aid) and exists (select 1 from public.appraisal_snapshots where id = sid and sealed_at is not null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a sold home shown: it goes, sealed'); end if;
  if coalesce(( (select not exists (select 1 from jsonb_array_elements(content->'sections') s where s->>'type' = 'closer') and exists (select 1 from jsonb_array_elements(content->'sections') s where s->>'type' = 'docs') from public.appraisal_snapshots where id = sid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the copy has no closing panel, and the guides'); end if;
  if coalesce(( (select exists (select 1 from jsonb_array_elements(content->'sections') s where s->>'text' = 'Inspected by video link.') from public.appraisal_snapshots where id = sid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('it says how he saw it'); end if;
  begin execute  format('update public.appraisal_views set setup = setup - ''basic'' where id = %L', aid); bad := bad || E'\n' || upper('sent, so it never changes') || ' WAS ALLOWED'; exception when others then if position('never changes' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sent, so it never changes') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── an updated version: how he inspected the home is said again ──
  j2 := public.agent_appraisal_new_version(aid); k := (j2->>'appraisal_id')::uuid;
  if coalesce(( (select setup->'basic' = 'true'::jsonb and not (setup ? 'inspected') and status = 'draft' from public.appraisal_views where id = k)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the update is basic, and doesn''t say how he saw it'); end if;
  if coalesce(( (select not exists (select 1 from jsonb_array_elements(sections) s where s->>'text' like 'Inspected%') and sections->0->>'text' = 'Hello' and jsonb_array_length(sections) = 2 from public.appraisal_views where id = k)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor do its words, and the rest of them are there'); end if;
  if coalesce(( (select setup->>'inspected' = 'video' from public.appraisal_views where id = aid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the one sent still says it'); end if;
  if coalesce(( (select count(*) = 2 and bool_and(sale_id is null) from public.appraisal_comps where appraisal_id = k)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its sale came without its link to the library, as live does it'); end if;
  begin execute  format('select public.agent_appraisal_send(%L, %L, %L, %L)', k, array['rb-owner@example.com'], 'Your appraisal: RB', 'Hello [the appraisal link]'); bad := bad || E'\n' || upper('sent as it is') || ' WAS ALLOWED'; exception when others then if position('how you inspected' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sent as it is') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── an ordinary appraisal is as it was ──
  insert into public.properties (address) values ('4 Rbquick Street, Rbvale') returning id into k; insert into public.property_people (property_id, position, legal_name, email, role) values (k, 1, 'Robin Rbowner', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, setup, fields, sections) values (k, 'RB', '4 Rbquick Street, Rbvale', '{"v":1,"method":"deadline","inspected":"person"}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[]') returning id into aid;
  j2 := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'Your appraisal: RB', 'Hello [the appraisal link]');
  if coalesce(( (select exists (select 1 from jsonb_array_elements(content->'sections') s where s->>'type' = 'closer') from public.appraisal_snapshots where id = (j2->>'snapshot_id')::uuid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sent with nothing asked of it, and its closing panel'); end if;

  begin j := public.agent_appraisal_new_version(aid); if coalesce(( (select setup->>'inspected' = 'person' from public.appraisal_views where id = (j->>'appraisal_id')::uuid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an update of an ordinary one is a copy, as it was'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nORDINARY UPDATE: ' || sqlerrm; end if; end;

  -- ── a home whose appraisal they already have ──
  j2 := public.agent_quick_list(gen_random_uuid(), k, null, false, '[{"legal_name":"Robin Rbowner","email":"rb-owner@example.com"}]');
  if coalesce(( j2->>'appraisal_id' = aid::text and (j2->'appraisal_sent'->>'version') = '1' and j2->'appraisal_sent' ? 'sent_at' and (select count(*) from public.appraisal_views where property_id = k) = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no new appraisal, and it says which'); end if;
  begin perform public.agent_appraisal_withdraw((j2->'appraisal_sent'->>'chain_id')::uuid, 1, 'market', 'RB something has changed.'); j2 := public.agent_quick_list(gen_random_uuid(), k, null, false, '[{"legal_name":"Robin Rbowner","email":"rb-owner@example.com"}]');
    if coalesce(( j2->>'appraisal_id' <> aid::text and j2->'appraisal_sent' = 'null'::jsonb and (select config->'quick'->>'appraisal' = j2->>'appraisal_id' from public.agreements where id = (j2->>'agreement_id')::uuid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('withdrawn: a new basic one, on the same agreement'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nWITHDRAWN: ' || sqlerrm; end if; end;

  -- ── an agreement already on its way ──
  foreach k0 in array array['sent|with them to sign', 'parked|with their lawyer', 'signed|countersign', 'countersigned|already listed'] loop
    begin update public.agreements set status = split_part(k0, '|', 1) where id = ag; select count(*) into n from public.agreement_people where agreement_id = ag;
      begin execute  format('select public.agent_quick_list(%L, %L, null, false, %L)', gen_random_uuid(), pid, '[{"legal_name":"New Rbperson"}]'); bad := bad || E'\n' || upper('an agreement that is ' || split_part(k0, '|', 1)) || ' WAS ALLOWED'; exception when others then if position(split_part(k0, '|', 2) in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an agreement that is ' || split_part(k0, '|', 1)) || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
      begin perform public.agent_quick_list(gen_random_uuid(), pid, null, false, '[{"legal_name":"New Rbperson"}]'); exception when others then get stacked diagnostics k0 = pg_exception_detail; if coalesce(( k0 = 'agreement ' || ag::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and it says which one, to open'); end if; end;
      if coalesce(( n = (select count(*) from public.agreement_people where agreement_id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody was added to it'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nOUT: ' || sqlerrm; end if; end; end loop;
  begin update public.agreement_people set signed_at = now() where agreement_id = ag and position = 1; begin execute  format('select public.agent_quick_list(%L, %L, null, false, %L)', gen_random_uuid(), pid, '[{"legal_name":"New Rbperson"}]'); bad := bad || E'\n' || upper('a draft someone has signed') || ' WAS ALLOWED'; exception when others then if position('already signed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a draft someone has signed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nSIGNED: ' || sqlerrm; end if; end;
  begin update public.agreements set status = 'ended' where id = ag; j2 := public.agent_quick_list(gen_random_uuid(), pid, null, false, '[{"legal_name":"New Rbperson"}]'); if coalesce(( j2->>'agreement_id' <> ag::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one that has ended: a new one'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nENDED: ' || sqlerrm; end if; end;

  -- ── the second owner, after the first has signed ──
  insert into auth.users (id, email) values (u2, 'rb-owner@example.com');
  insert into public.properties (address) values ('9 Rbquick Street, Rbvale') returning id into k; insert into public.agreements (property_id, address, status, sent_at) values (k, '9 Rbquick Street, Rbvale', 'sent', now()) returning id into ag;
  insert into public.agreement_people (agreement_id, position, legal_name, pref_name, email, phone) values (ag, 1, 'Robin Rbfirst', 'Robin', 'rb-first@example.com', '') returning id into p1; insert into public.agreement_people (agreement_id, position, legal_name, email, phone, user_id) values (ag, 2, 'Casey Rbsecond', 'rb-owner@example.com', '', u2) returning id into p2;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', u2, 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text, true);
  perform public.vendor_set_legal(ag, 'waive'); perform public.vendor_set_legal(ag, 'have'); perform public.vendor_upsert_person(ag, p1, 'Robin Rbfirst', 'Rob', 'rb-first@example.com', ''); perform public.vendor_send_to_lawyer(ag, 'Pat Rblaw', 'Rb Law', 'pat@rblaw.example', null);
  if coalesce(( (select legal->>'choice' = 'have' and status = 'parked' from public.agreements where id = ag) and (select pref_name = 'Rob' from public.agreement_people where id = p1) and (select count(*) = 1 from public.lawyer_links where agreement_id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('before anyone signs: all of it, as it was'); end if;
  update public.agreement_people set signed_at = now() where id = p1; select legal into had from public.agreements where id = ag;
  begin execute  format('select public.vendor_set_legal(%L, ''waive'')', ag); bad := bad || E'\n' || upper('another answer about legal advice') || ' WAS ALLOWED'; exception when others then if position('can''t change now' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another answer about legal advice') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform public.vendor_set_legal(ag, 'have'); if coalesce(( (select legal = had and status = 'sent' from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same answer again'); end if;
  begin execute  format('select public.vendor_send_to_lawyer(%L, ''Pat Rblaw'', ''Rb Law'', ''pat@rblaw.example'', null)', ag); bad := bad || E'\n' || upper('sent to a lawyer') || ' WAS ALLOWED'; exception when others then if position('already signed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sent to a lawyer') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('select public.vendor_send_to_lawyer(%L, ''Pat Rblaw'', ''Rb Law'', ''pat@rblaw.example'')', ag); bad := bad || E'\n' || upper('and by the older one') || ' WAS ALLOWED'; exception when others then if position('already signed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and by the older one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce(( (select count(*) = 1 from public.lawyer_links where agreement_id = ag) and (select status = 'sent' from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no link was made, and it is still with them'); end if;
  begin execute  format('select public.vendor_upsert_person(%L, null, ''Alex Rbthird'', '''', ''rb-third@example.com'', '''')', ag); bad := bad || E'\n' || upper('somebody added') || ' WAS ALLOWED'; exception when others then if position('who is on it can''t change' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('somebody added') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('select public.vendor_upsert_person(%L, %L, ''Casey Rbother'', '''', ''rb-owner@example.com'', '''')', ag, p2); bad := bad || E'\n' || upper('their own legal name') || ' WAS ALLOWED'; exception when others then if position('who is on it can''t change' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('their own legal name') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform public.vendor_upsert_person(ag, p2, 'Casey Rbsecond', 'Case', 'rb-owner@example.com', '021 555 0101');
  if coalesce(( (select legal_name = 'Casey Rbsecond' and pref_name = 'Case' and phone = '021 555 0101' from public.agreement_people where id = p2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what they like to be called, and their phone, still can'); end if;
  update public.agreement_people set legal_name = '' where id = p2; perform public.vendor_upsert_person(ag, p2, 'Casey Rbsecond', 'Case', 'rb-owner@example.com', ''); if coalesce(( (select legal_name = 'Casey Rbsecond' from public.agreement_people where id = p2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an empty name can still be filled in'); end if;
  update public.agreements set legal = legal - 'choice' where id = ag; perform public.vendor_set_legal(ag, 'waive'); if coalesce(( (select legal->>'choice' = 'waive' from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no answer yet: it can still be given'); end if; perform set_config('request.jwt.claims', agent, true);

  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
