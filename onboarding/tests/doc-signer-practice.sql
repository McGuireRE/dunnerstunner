-- Rollback test for migration 123 (Doc signer). tests/doc-signer-rollback.js puts the whole migration inside the block, so one statement applies it, runs the checks and
-- then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented homes, people and figures only; no email is sent.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; j2 jsonb; w jsonb; pid uuid; q uuid; o1 uuid; o2 uuid; o3 uuid; s1 uuid := gen_random_uuid(); s2 uuid := gen_random_uuid(); s3 uuid := gen_random_uuid(); k uuid; dr uuid := gen_random_uuid(); dr2 uuid := gen_random_uuid(); bl uuid := gen_random_uuid(); mp uuid := gen_random_uuid(); n int; lh uuid;
  agent text; owner1 text; b_off text; b_props text; b_sign text; b_ev text; b_funcs text; b_trg text; b_pol text; b_tab text; h text := repeat('a1', 32); pr text; det jsonb; t0 int; l0 int;
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e7', 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  det := '{"email":"rb-buyer@example.com","phone":"021 555 0100","seen_docs":"yes","sign":"digital","price":"500000","settlement":{"kind":"relative","days":20},"conditions":[],"purchasers":[{"first":"Ana","last":"Rbbuyer","email":"rb-buyer@example.com","phone":"021 555 0100"}],"kiwisaver":false,"related":false,"lawyer_approval":false,"nominee":false,"privacy":true}';
  select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into b_off from public.property_offers x; select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into b_props from public.properties x;
  select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into b_sign from public.offer_signings x; select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into b_ev from public.offer_events x;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('guard_offer', 'is_property_party', 'timeline_signs');
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into b_trg from pg_trigger where not tgisinternal; select md5(string_agg(to_jsonb(x)::text, '|' order by x.tablename, x.policyname)) into b_pol from pg_policies x where schemaname = 'public';
  select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) into b_tab from information_schema.columns c where c.table_schema = 'public';

set local lock_timeout = '5s';
do $x$ begin
  if md5((select prosrc from pg_proc where oid = 'public.guard_offer()'::regprocedure)) <> 'e7712193d88c156648eb376c65f671be' then raise exception 'guard_offer has changed since 123 was written. Bring its new lines in first'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.is_property_party(uuid)'::regprocedure)) <> '62dbf513444b28f5c14bc17d0564f948' then raise exception 'is_property_party has changed since 123 was written. Bring its new lines in first'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.timeline_signs(uuid)'::regprocedure)) <> '714cd63c557dc5d0513b7763b294eb46' then raise exception 'timeline_signs has changed since 123 was written. Bring its new lines in first'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.agent_offer_add(uuid,jsonb)'::regprocedure)) <> '9137e2cd3c51239c2872eed6ee81e67b' then raise exception 'agent_offer_add has changed since 123 was written. Read it again first'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.lead_property_for(text)'::regprocedure)) <> 'b94eeedce8fe0c0cfee38d52504d5b27' then raise exception 'lead_property_for has changed since 123 was written. Read it again first'; end if;
end $x$;

alter table public.property_offers add column doc jsonb check (doc is null or (jsonb_typeof(doc) = 'object' and doc->>'v' = '1' and doc->>'kind' in ('sale', 'any') and length(doc::text) <= 20000) is true);
comment on column public.property_offers.doc is 'Null: an ordinary offer. Else made in Doc signer (123): {v, kind, ...}. Its kind never changes.';
alter table public.properties add column doc_draft jsonb check (doc_draft is null or (jsonb_typeof(doc_draft) = 'object' and doc_draft->>'v' = '1' and doc_draft->>'kind' = 'sale' and length(doc_draft::text) <= 20000) is true);
comment on column public.properties.doc_draft is 'Doc signer (123): an agreement being got ready for this home, before its offer is filled in.';

do $x$ declare d text; a text := E'  if tg_op = ''INSERT'' then\n'; b text := E'  if new.submission is distinct from old.submission and old.submission is not null then'; begin
  d := pg_get_functiondef('public.guard_offer()'::regprocedure);
  if length(d) - length(replace(d, a, '')) <> length(a) or length(d) - length(replace(d, b, '')) <> length(b) then raise exception '123: guard_offer isn''t as expected'; end if;
  d := replace(d, a, a || E'    if new.doc is not null then raise exception ''An agreement is started in Doc signer''; end if;   -- 123\n');
  d := replace(d, b, E'  -- 123: the mark that it was made in Doc signer is put on once, as it is made, and what kind of document it is never changes\n'
    || E'  if new.doc is distinct from old.doc and not (fn and new.doc is not null and case when old.doc is null then coalesce(current_setting(''offers.doc_new'', true), '''') = old.id::text and old.source = ''agent'' else new.doc->>''kind'' = old.doc->>''kind'' end) then raise exception ''That cannot be changed''; end if;\n' || b);
  execute d;
end $x$;

create or replace function public.is_property_party(pid uuid) returns boolean language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and not exists (select 1 from public.properties h where h.id = pid and h.profile_only) and (
    exists (select 1 from public.property_people pp where pp.property_id = pid and pp.role <> 'former' and (pp.user_id = auth.uid() or (pp.email <> '' and lower(pp.email) = lower(coalesce(auth.jwt()->>'email','')))))
    or exists (select 1 from public.agreements a where a.property_id = pid and a.status not in ('ended','cancelled') and public.is_party(a.id))
    or exists (select 1 from public.prelistings pl join public.properties p on p.id = pl.property_id where pl.property_id = pid and pl.status <> 'closed'
               and pl.created_at >= coalesce(p.cycle_at, '-infinity'::timestamptz)
               and (pl.user_id = auth.uid() or lower(pl.contact_email) = lower(coalesce(auth.jwt()->>'email','')))));
$$;

create function public.doc_listed(p_property uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.agreements a join public.properties p on p.id = a.property_id where a.property_id = p_property and a.status = 'countersigned' and a.created_at >= coalesce(p.cycle_at, '-infinity'::timestamptz))
$$;
do $x$ declare d text; a text := 'where o.property_id = p_property and not coalesce(o.suspected_spam, false) and'; begin
  d := pg_get_functiondef('public.timeline_signs(uuid)'::regprocedure);
  if length(d) - length(replace(d, a, '')) <> length(a) then raise exception '123: timeline_signs isn''t as expected'; end if;
  execute replace(d, a, 'where o.property_id = p_property and not coalesce(o.suspected_spam, false) and (o.doc is null or (o.doc->>''kind'' = ''sale'' and public.doc_listed(p_property))) and');
end $x$;
create function public.doc_facts_now(p_property uuid, p_offer uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('address', h.address, 'legal', coalesce(d.doc->>'legal', h.legal_description, ''), 'title', coalesce(d.doc->>'title', h.title_ref, ''), 'lawyer', coalesce(d.doc->'lawyer', '{}'::jsonb), 'holder', coalesce(d.doc->>'holder', ''),
    'sellers', (select coalesce(jsonb_agg(jsonb_build_object('id', pp.id, 'name', pp.legal_name, 'email', pp.email) order by pp.position, pp.legal_name, pp.id), '[]'::jsonb) from public.property_people pp where pp.property_id = h.id and coalesce(pp.role, 'owner') = 'owner'))
  from public.properties h cross join lateral (select coalesce(case when p_offer is null then h.doc_draft else (select o.doc from public.property_offers o where o.id = p_offer and o.property_id = h.id) end, '{}'::jsonb) doc) d
  where h.id = p_property
$$;
create function public.doc_print(p_property uuid, p_offer uuid) returns text language sql stable security definer set search_path = public as $$
  select md5(jsonb_build_array(f->'address', f->'legal', f->'title', f->'lawyer', f->'holder', (select coalesce(jsonb_agg(btrim(s->>'name') order by n), '[]'::jsonb) from jsonb_array_elements(f->'sellers') with ordinality t(s, n)))::text)
  from (select public.doc_facts_now(p_property, p_offer) f) q
$$;
create function public.doc_row(p_property uuid, p_offer uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('property_id', h.id, 'offer_id', p_offer, 'profile_only', h.profile_only, 'listed', public.doc_listed(h.id),
    'readdress', h.profile_only and not exists (select 1 from public.leads l where l.property_id = h.id),
    'sent', p_offer is not null and exists (select 1 from public.offer_signings s where s.offer_id = p_offer and s.status not in ('cancelled', 'withdrawn')),
    'agreed', p_offer is not null and exists (select 1 from public.offer_agreements a where a.offer_id = p_offer),
    'now', public.doc_facts_now(h.id, p_offer), 'print', public.doc_print(h.id, p_offer))
  from public.properties h where h.id = p_property
$$;
create function public.guard_doc_facts() returns trigger language plpgsql security definer set search_path = public as $$
declare d public.offer_drafts; o public.property_offers;
begin
  if tg_table_name = 'offer_signings' then if new.round_no <> 1 then return new; end if; end if;
  select * into d from public.offer_drafts where id = new.draft_id; select * into o from public.property_offers where id = d.offer_id;
  if o.doc->>'kind' = 'sale' and (d.edits#>>'{items,doc_print}') is distinct from public.doc_print(o.property_id, o.id) then raise exception 'The home or the sellers have changed since this draft. Make it again first'; end if;
  return new;
end $$;
create trigger guard_doc_facts before insert on public.offer_draft_approvals for each row execute function public.guard_doc_facts();
create trigger guard_doc_facts before insert on public.offer_signings for each row execute function public.guard_doc_facts();

create function public.agent_doc_home(p_property uuid, p_address text) returns jsonb language plpgsql security definer set search_path = public as $$
declare me text := public.offer_agent(); pid uuid := p_property; mk boolean := false; h public.properties;
begin
  if pid is null then
    if length(public.lead_addr(p_address)) < 5 then raise exception 'Type the address first'; end if;
    select property_id, made into pid, mk from public.lead_property_for(p_address);
  end if;
  select * into h from public.properties where id = pid for update;
  if h.id is null then raise exception 'No such property'; end if;
  if public.property_is_removed(h.id) then raise exception 'That address is a property file in Removed. Put it back first'; end if;
  if h.doc_draft is null then update public.properties set doc_draft = jsonb_build_object('v', 1, 'kind', 'sale', 'by', me, 'at', now()) where id = pid; end if;
  return public.doc_row(pid, null) || jsonb_build_object('made', mk);
end $$;
create function public.agent_doc_read(p_property uuid, p_offer uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.offer_agent();
  if p_offer is null and not exists (select 1 from public.properties where id = p_property and doc_draft is not null)
    or p_offer is not null and not exists (select 1 from public.property_offers where id = p_offer and property_id = p_property and doc is not null) then return null; end if;
  return public.doc_row(p_property, p_offer);
end $$;
create function public.agent_doc_save(p_property uuid, p_offer uuid, p jsonb, p_was jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare me text := public.offer_agent(); o public.property_offers; h public.properties; cur jsonb; st jsonb := '{}'; k text; d jsonb; s jsonb; n int := 0; ids uuid[] := '{}'; sid uuid; nm text; em text; w public.property_people;
begin
  if jsonb_typeof(p) is distinct from 'object' or p = '{}'::jsonb or jsonb_typeof(p_was) is distinct from 'object' or length(p::text) > 20000 then raise exception 'Nothing to save'; end if;
  if p_offer is not null then
    select * into o from public.property_offers where id = p_offer for update;
    if o.id is null or o.property_id is distinct from p_property or o.doc->>'kind' is distinct from 'sale' then raise exception 'No such agreement'; end if;
  end if;
  select * into h from public.properties where id = p_property for update;
  if h.id is null then raise exception 'No such property'; end if;
  if public.property_is_removed(h.id) then raise exception 'That address is a property file in Removed. Put it back first'; end if;
  d := case when p_offer is null then h.doc_draft else o.doc end; if d is null then raise exception 'No such agreement'; end if;
  cur := public.doc_facts_now(h.id, p_offer);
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
      if w.id is null then insert into public.property_people (id, property_id, position, legal_name, email, role, source, name_from) values (sid, h.id, n, nm, em, 'owner', 'doc', 'agent');
      elsif (w.legal_name, w.email, w.position, w.role) is distinct from (nm, em, n, 'owner') then
        update public.property_people set legal_name = nm, email = em, position = n, role = 'owner', name_from = case when legal_name is distinct from nm then 'agent' else name_from end where id = sid; end if;
    end loop;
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
create function public.agent_doc_drop(p_property uuid) returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.offer_agent();
  update public.properties set doc_draft = null where id = p_property and doc_draft is not null;
end $$;

revoke all on function public.doc_listed(uuid), public.doc_facts_now(uuid, uuid), public.doc_print(uuid, uuid), public.doc_row(uuid, uuid), public.guard_doc_facts(),
  public.agent_doc_home(uuid, text), public.agent_doc_read(uuid, uuid), public.agent_doc_save(uuid, uuid, jsonb, jsonb), public.agent_doc_offer(uuid, jsonb, uuid), public.agent_doc_drop(uuid) from public, anon, authenticated;
grant execute on function public.agent_doc_home(uuid, text), public.agent_doc_read(uuid, uuid), public.agent_doc_save(uuid, uuid, jsonb, jsonb), public.agent_doc_offer(uuid, jsonb, uuid), public.agent_doc_drop(uuid) to authenticated;

  -- ── what it leaves alone ──
  if coalesce(( b_off = (select md5(coalesce(string_agg((to_jsonb(x) - 'doc')::text, '|' order by x.id), '')) from public.property_offers x) and not exists (select 1 from public.property_offers where doc is not null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no offer changed, and none is marked'); end if;
  if coalesce(( b_props = (select md5(coalesce(string_agg((to_jsonb(x) - 'doc_draft')::text, '|' order by x.id), '')) from public.properties x) and not exists (select 1 from public.properties where doc_draft is not null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no home changed'); end if;
  if coalesce(( b_sign = (select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) from public.offer_signings x)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no signing changed'); end if;
  if coalesce(( b_ev = (select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) from public.offer_events x)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no offer record changed'); end if;
  if coalesce(( b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('guard_offer', 'is_property_party', 'timeline_signs', 'doc_listed', 'doc_facts_now', 'doc_print', 'doc_row', 'guard_doc_facts', 'agent_doc_home', 'agent_doc_read', 'agent_doc_save', 'agent_doc_offer', 'agent_doc_drop'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no other function changed'); end if;
  if coalesce(( b_trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal and tgname <> 'guard_doc_facts')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no other trigger changed, the ones on signed records among them'); end if;
  if coalesce(( b_pol = (select md5(string_agg(to_jsonb(x)::text, '|' order by x.tablename, x.policyname)) from pg_policies x where schemaname = 'public')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no policy changed'); end if;
  if coalesce(( b_tab = (select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) from information_schema.columns c where c.table_schema = 'public' and c.column_name not in ('doc', 'doc_draft'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('two columns added and nothing else'); end if;

  -- ── who may call it ──
  perform set_config('request.jwt.claims', owner1, true);
  begin execute  $q$select public.agent_doc_home(null, '1 Rbdoc Road, Rbvale')$q$; bad := bad || E'\n' || upper('someone else starting one') || ' WAS ALLOWED'; exception when others then if position('Only Tim' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone else starting one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  $q$select public.agent_doc_read(gen_random_uuid(), null)$q$; bad := bad || E'\n' || upper('someone else reading one') || ' WAS ALLOWED'; exception when others then if position('Only Tim' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone else reading one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  $q$select public.agent_doc_save(gen_random_uuid(), null, '{"title":"x"}', '{"title":""}')$q$; bad := bad || E'\n' || upper('someone else saving one') || ' WAS ALLOWED'; exception when others then if position('Only Tim' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone else saving one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  $q$select public.agent_doc_offer(gen_random_uuid(), '{}', gen_random_uuid())$q$; bad := bad || E'\n' || upper('someone else adding its offer') || ' WAS ALLOWED'; exception when others then if position('Only Tim' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone else adding its offer') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  $q$select public.agent_doc_drop(gen_random_uuid())$q$; bad := bad || E'\n' || upper('someone else taking one off') || ' WAS ALLOWED'; exception when others then if position('Only Tim' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone else taking one off') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce(( not has_function_privilege('authenticated', 'public.doc_row(uuid,uuid)', 'execute') and not has_function_privilege('authenticated', 'public.doc_facts_now(uuid,uuid)', 'execute') and not has_function_privilege('authenticated', 'public.doc_print(uuid,uuid)', 'execute')
    and not has_function_privilege('authenticated', 'public.doc_listed(uuid)', 'execute') and not has_function_privilege('authenticated', 'public.guard_doc_facts()', 'execute') and not has_function_privilege('anon', 'public.agent_doc_home(uuid,text)', 'execute')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the inside ones can''t be called from the browser'); end if;
  perform set_config('request.jwt.claims', agent, true);

  -- ── an address that isn't on file ──
  select count(*) into l0 from public.leads; select count(*) into t0 from public.property_timelines;
  begin execute  $q$select public.agent_doc_home(null, '  ')$q$; bad := bad || E'\n' || upper('no address') || ' WAS ALLOWED'; exception when others then if position('Type the address' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no address') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  j := public.agent_doc_home(null, '1 Rbdoc  Road, Rbvale'); pid := (j->>'property_id')::uuid;
  if coalesce(( (j->>'made')::boolean and (j->>'profile_only')::boolean and not (j->>'listed')::boolean and (j->>'readdress')::boolean and (select profile_only and address = '1 Rbdoc Road, Rbvale' from public.properties where id = pid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a home on record only'); end if;
  if coalesce(( j->'now' = '{"address":"1 Rbdoc Road, Rbvale","legal":"","title":"","lawyer":{},"holder":"","sellers":[]}'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing chosen to begin with'); end if;
  if coalesce(( (public.agent_doc_home(null, '1 rbdoc road, rbvale')->>'property_id')::uuid = pid and (public.agent_doc_home(pid, null)->>'made')::boolean = false), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('again: the same one'); end if;
  if coalesce(( l0 = (select count(*) from public.leads) and t0 = (select count(*) from public.property_timelines)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no lead and no timeline'); end if;
  if coalesce(( not exists (select 1 from public.area_report_listings() x where x.id = pid) and not exists (select 1 from public.property_homes_open() x where x.property_id = pid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not a listing, nor an open home on the map'); end if;

  -- ── home and sellers ──
  w := j->'now';
  j := public.agent_doc_save(pid, null, jsonb_build_object('legal', 'Lot 1 RB 123', 'title', 'RB1/23', 'holder', 'vendor_lawyer', 'lawyer', '{"firm":"Rb Law","person":"Pat Rblaw","email":"Pat@rblaw.example","junk":"x"}'::jsonb), w);
  if coalesce(( (j->>'ok')::boolean and j->'now'->>'legal' = 'Lot 1 RB 123' and j->'now'->>'holder' = 'vendor_lawyer' and j->'now'->'lawyer' = '{"firm":"Rb Law","person":"Pat Rblaw","email":"pat@rblaw.example"}'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('saved, tidy'); end if;
  if coalesce(( (select title_ref = 'RB1/23' and legal_description = 'Lot 1 RB 123' from public.properties where id = pid) and exists (select 1 from public.property_fact_values where property_id = pid and key = 'title_ref' and source = 'tim')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the home has its own facts, as his entries'); end if;
  w := j->'now'; j2 := jsonb_build_array(jsonb_build_object('id', s1, 'name', 'Robin  Rbowner', 'email', 'rb-owner@example.com'), jsonb_build_object('id', s2, 'name', 'Sam Rbowner', 'email', ''), jsonb_build_object('id', s3, 'name', '', 'email', ''));
  j := public.agent_doc_save(pid, null, jsonb_build_object('sellers', j2), w);
  if coalesce(( (select string_agg(legal_name || '|' || position || '|' || role, ',' order by position) from public.property_people where property_id = pid) = 'Robin Rbowner|1|owner,Sam Rbowner|2|owner' and jsonb_array_length(j->'now'->'sellers') = 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('two sellers, and the empty row is nobody'); end if;
  if coalesce(( public.agent_doc_save(pid, null, jsonb_build_object('sellers', j->'now'->'sellers'), j->'now')->'now' = j->'now' and (select count(*) = 2 from public.property_people where property_id = pid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sent twice, the same two'); end if;
  j2 := public.agent_doc_save(pid, null, '{"title":"RB9/99"}', w || '{"title":"something else"}');
  if coalesce(( not (j2->>'ok')::boolean and j2->'stale' = '{"title":"RB1/23"}'::jsonb and (select title_ref = 'RB1/23' from public.properties where id = pid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changed somewhere else: nothing saved, and it says what is there'); end if;
  begin execute  format('select public.agent_doc_save(%L, null, ''{"stage":"sold"}'', ''{"stage":""}'')', pid); bad := bad || E'\n' || upper('a box that isn''t one') || ' WAS ALLOWED'; exception when others then if position('Nothing to save' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a box that isn''t one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_doc_save(%L, null, ''{"holder":"me"}'', %L)', pid, j->'now'); bad := bad || E'\n' || upper('a holder that isn''t one') || ' WAS ALLOWED'; exception when others then if position('who holds the deposit' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a holder that isn''t one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_doc_save(%L, null, %L, %L)', pid, jsonb_build_object('sellers', jsonb_build_array(jsonb_build_object('id', s1, 'name', 'Robin Rbowner', 'email', 'nope'))), j->'now'); bad := bad || E'\n' || upper('an email that isn''t one') || ' WAS ALLOWED'; exception when others then if position('Robin Rbowner''s email' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an email that isn''t one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_doc_save(%L, null, %L, %L)', pid, jsonb_build_object('sellers', jsonb_build_array(jsonb_build_object('id', s1, 'name', '', 'email', ''))), j->'now'); bad := bad || E'\n' || upper('a seller with their name emptied') || ' WAS ALLOWED'; exception when others then if position('or take them off' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller with their name emptied') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  insert into public.properties (address) values ('9 Rbdoc Road, Rbvale') returning id into q; insert into public.property_people (id, property_id, position, legal_name, email, role) values (s3, q, 1, 'Old Rbowner', 'rb-old@example.com', 'owner') ;
  begin execute  format('select public.agent_doc_save(%L, null, %L, %L)', pid, jsonb_build_object('sellers', jsonb_build_array(jsonb_build_object('id', s3, 'name', 'Old Rbowner', 'email', ''))), j->'now'); bad := bad || E'\n' || upper('a seller from another home') || ' WAS ALLOWED'; exception when others then if position('check the sellers' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller from another home') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  j := public.agent_doc_save(pid, null, jsonb_build_object('sellers', jsonb_build_array(j->'now'->'sellers'->0)), j->'now');
  if coalesce(( jsonb_array_length(j->'now'->'sellers') = 1 and not exists (select 1 from public.property_people where id = s2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one typed here by mistake goes'); end if;
  j := public.agent_doc_read(pid, null);
  if coalesce(( public.agent_doc_save(pid, null, '{"address":"1A Rbdoc Road, Rbvale"}', j->'now')->'now'->>'address' = '1A Rbdoc Road, Rbvale'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the address put right'); end if;
  begin execute  format('select public.agent_doc_save(%L, null, ''{"address":"9 rbdoc road, Rbvale"}'', %L)', pid, public.agent_doc_read(pid, null)->'now'); bad := bad || E'\n' || upper('to one that is another home') || ' WAS ALLOWED'; exception when others then if position('already on file' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('to one that is another home') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── a home that is on file, with an old owner ──
  j := public.agent_doc_home(q, null); if coalesce(( j->'now'->'sellers'->0->>'name' = 'Old Rbowner' and not (j->>'readdress')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its owner is brought in to check'); end if;
  begin execute  format('select public.agent_doc_save(%L, null, ''{"address":"10 Rbdoc Road, Rbvale"}'', %L)', q, j->'now'); bad := bad || E'\n' || upper('its address isn''t changed here') || ' WAS ALLOWED'; exception when others then if position('on its own page' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its address isn''t changed here') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  k := gen_random_uuid(); j := public.agent_doc_save(q, null, jsonb_build_object('sellers', jsonb_build_array(jsonb_build_object('id', k, 'name', 'New Rbowner', 'email', ''))), j->'now');
  if coalesce(( (select role = 'former' from public.property_people where id = s3) and (select role = 'owner' and position = 1 from public.property_people where id = k)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the old one is kept as a past owner'); end if;
  perform public.agent_doc_drop(q); if coalesce(( public.agent_doc_read(q, null) is null and (select doc_draft is null and not profile_only from public.properties where id = q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('taken off the list, the home as it was'); end if;

  -- ── sellers' sign-in ──
  perform set_config('request.jwt.claims', owner1, true);
  if coalesce(( not public.is_property_party(pid) and not public.timeline_party(pid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone put down as its owner can''t open the home'); end if;
  update public.properties set profile_only = false where id = pid; if coalesce(( public.is_property_party(pid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('they could if it were a property file'); end if; 
  perform set_config('request.jwt.claims', agent, true);
  insert into public.property_people (property_id, position, legal_name, email, role) values (q, 2, 'Robin Rbowner', 'rb-owner@example.com', 'owner'); perform set_config('request.jwt.claims', owner1, true);
  if coalesce(( public.is_property_party(q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an ordinary home''s owner reads it as before'); end if; perform set_config('request.jwt.claims', agent, true);

  -- ── the offer ──
  j := public.agent_doc_home(null, '2 Rbdoc Road, Rbvale'); pid := (j->>'property_id')::uuid; k := gen_random_uuid();
  j := public.agent_doc_save(pid, null, jsonb_build_object('title', 'RB2/2', 'holder', 'nzret', 'sellers', jsonb_build_array(jsonb_build_object('id', s2, 'name', 'Robin Rbowner', 'email', 'rb-owner@example.com'))), j->'now');
  o1 := public.agent_doc_offer(pid, det, k);
  if coalesce(( (select source = 'agent' and status = 'received' and amount = 500000 and doc->>'kind' = 'sale' and doc->>'title' = 'RB2/2' and doc->>'holder' = 'nzret' and doc->>'key' = k::text from public.property_offers where id = o1) and (select doc_draft is null from public.properties where id = pid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an offer like any other, marked'); end if;
  if coalesce(( public.agent_doc_offer(pid, det, k) = o1 and (select count(*) = 1 from public.property_offers where property_id = pid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('tapped twice: one'); end if;
  begin execute  format('select public.agent_doc_offer(%L, %L, gen_random_uuid())', pid, det); bad := bad || E'\n' || upper('another with none started') || ' WAS ALLOWED'; exception when others then if position('Start this one' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another with none started') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  o2 := public.agent_offer_add(q, det); if coalesce(( (select doc is null from public.property_offers where id = o2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an ordinary offer isn''t marked'); end if;
  if coalesce(( not exists (select 1 from public.timeline_signs(pid) x where x.sign like 'offer:%') and exists (select 1 from public.timeline_signs(q) x where x.sign = 'offer:' || o2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no timeline sign for a home not listed'); end if;
  begin insert into public.agreements (property_id, status) values (pid, 'countersigned'); if coalesce(( exists (select 1 from public.timeline_signs(pid) x where x.sign = 'offer:' || o1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and there is one once it is'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nLISTED SIGN: ' || sqlerrm; end if; end;
  if coalesce(( coalesce(current_setting('offers.fn', true), '') = '' and coalesce(current_setting('offers.doc_new', true), '') = ''), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the mark is off after'); end if;
  -- the mark and its kind
  begin execute  format('update public.property_offers set doc = doc || ''{"holder":"vendor_lawyer"}'' where id = %L', o1); bad := bad || E'\n' || upper('the mark changed by hand') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the mark changed by hand') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('update public.property_offers set doc = ''{"v":1,"kind":"any"}'' where id = %L', o2); bad := bad || E'\n' || upper('an ordinary offer marked by hand') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an ordinary offer marked by hand') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('insert into public.property_offers (property_id, source, doc) values (%L, ''manual'', ''{"v":1,"kind":"any"}'')', q); bad := bad || E'\n' || upper('one put in marked') || ' WAS ALLOWED'; exception when others then if position('Doc signer' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one put in marked') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('offers.fn', 'on', true);
  begin execute  format('update public.property_offers set doc = doc || ''{"kind":"any"}'' where id = %L', o1); bad := bad || E'\n' || upper('the kind changed, even inside') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the kind changed, even inside') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('update public.property_offers set doc = null where id = %L', o1); bad := bad || E'\n' || upper('the mark taken off, even inside') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the mark taken off, even inside') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('update public.property_offers set doc = ''{"v":1,"kind":"any"}'' where id = %L', o2); bad := bad || E'\n' || upper('an ordinary offer marked, even inside') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an ordinary offer marked, even inside') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('offers.fn', '', true);
  -- changed after: the record says so
  j := public.agent_doc_read(pid, o1); pr := j->>'print';
  j2 := public.agent_doc_save(pid, o1, '{"title":"RB2/3"}', j->'now');
  if coalesce(( j2->'now'->>'title' = 'RB2/3' and j2->>'print' <> pr and (select detail->'before'->>'title' = 'RB2/2' and detail->'after'->>'title' = 'RB2/3' from public.offer_events where offer_id = o1 and kind = 'doc_changed')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the title changed on the agreement, with a record'); end if;
  j := public.agent_doc_save(pid, o1, '{"title":"RB2/2"}', j2->'now'); if coalesce(( j->>'print' = pr), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('put back, the same print'); end if;
  if coalesce(( public.agent_doc_save(pid, o1, jsonb_build_object('sellers', jsonb_build_array(jsonb_build_object('id', s2, 'name', 'Robin Rbowner', 'email', 'rb-owner2@example.com'))), j->'now')->>'print' = pr), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an email isn''t on the paper'); end if;
  begin execute  format('select public.agent_doc_save(%L, %L, ''{"title":"x"}'', ''{"title":""}'')', q, o2); bad := bad || E'\n' || upper('an ordinary offer isn''t opened as one') || ' WAS ALLOWED'; exception when others then if position('No such agreement' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an ordinary offer isn''t opened as one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; if coalesce(( public.agent_doc_read(q, o2) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor read as one'); end if;

  -- ── a draft made with one set of sellers isn't sent with another ──
  set local session_replication_role = replica;
  insert into public.offer_blanks (id, property_id, document_id, sha256, size_bytes, file_name, pages, sizes, edition, edition_checked, created_by) values (bl, pid, gen_random_uuid(), h, 1, 'rb.pdf', 1, '[[595,842]]', 'RB', true, 'rb');
  insert into public.offer_blank_maps (id, blank_id, version, places, approved, created_by) values (mp, bl, 1, '[]', true, 'rb');
  insert into public.offer_drafts (id, offer_id, property_id, number, blank_id, blank_sha256, map_id, details, edits, placed, needs, path, sha256, size_bytes, created_by)
    select dr, o1, pid, 1, bl, h, mp, details, jsonb_build_object('items', jsonb_build_object('doc_print', pr), 'term_last', 20), '[]', '[]', 'rb-1', h, 1, 'rb' from public.property_offers where id = o1;
  insert into public.offer_drafts (id, offer_id, property_id, number, blank_id, blank_sha256, map_id, details, edits, placed, needs, path, sha256, size_bytes, created_by)
    select dr2, o2, q, 1, bl, h, mp, details, '{"term_last":20}', '[]', '[]', 'rb-2', h, 1, 'rb' from public.property_offers where id = o2;
  set local session_replication_role = origin;
  update public.property_people set legal_name = 'Robin Rbother' where id = s2;   -- on the home's own page
  begin execute  format('select public.agent_draft_approve(%L, %L, ''{}'')', dr, h); bad := bad || E'\n' || upper('approved with the sellers changed') || ' WAS ALLOWED'; exception when others then if position('have changed since this draft' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('approved with the sellers changed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.property_people set legal_name = 'Robin Rbowner' where id = s2;
  if coalesce(( (public.agent_draft_approve(dr, h, '{}')->>'ok')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('approved as made'); end if;
  if coalesce(( (public.agent_draft_approve(dr2, h, '{}')->>'ok')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an ordinary draft is approved as before'); end if;
  perform set_config('offers.fn', 'on', true); update public.properties set legal_description = 'Lot 9 RB' where id = pid;
  n := 0; begin insert into public.offer_signings (offer_id, property_id, draft_id, draft_sha256, method, pages, places, places_sha256, released_by) values (o1, pid, dr, h, 'in_person', '[[595,842]]', '[]', h, 'rb'); exception when others then n := case when sqlerrm like '%have changed since this draft%' then 1 else 2 end; end;
  if coalesce(( n <> 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the agreement keeps the words it was made with, so the home''s own changing doesn''t stop it'); end if;
  perform set_config('offers.fn', 'on', true); update public.property_people set legal_name = 'Robin Rbother' where id = s2;
  begin execute  format('insert into public.offer_signings (offer_id, property_id, draft_id, draft_sha256, method, pages, places, places_sha256, released_by) values (%L, %L, %L, %L, ''in_person'', ''[[595,842]]'', ''[]'', %L, ''rb'')', o1, pid, dr, h, h); bad := bad || E'\n' || upper('sent to sign with the sellers changed') || ' WAS ALLOWED'; exception when others then if position('have changed since this draft' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sent to sign with the sellers changed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.property_people set legal_name = 'Robin Rbowner' where id = s2;
  set local session_replication_role = replica; insert into public.offer_signings (offer_id, property_id, draft_id, draft_sha256, method, pages, places, places_sha256, released_by) values (o1, pid, dr, h, 'in_person', '[[595,842]]', '[]', h, 'rb'); set local session_replication_role = origin;
  perform set_config('offers.fn', '', true);
  begin execute  format('select public.agent_doc_save(%L, %L, ''{"title":"x"}'', %L)', pid, o1, public.agent_doc_read(pid, o1)->'now'); bad := bad || E'\n' || upper('home and sellers once it is with them') || ' WAS ALLOWED'; exception when others then if position('gone to be signed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('home and sellers once it is with them') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; if coalesce(( (public.agent_doc_read(pid, o1)->>'sent')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and the page is told'); end if;
  -- a seller's email is where their own link goes and isn't on the paper: that alone still goes in
  j := public.agent_doc_read(pid, o1)->'now'->'sellers';
  begin execute  format('select public.agent_doc_save(%L, %L, %L, %L)', pid, o1, jsonb_build_object('sellers', jsonb_set(j, '{0,name}', '"Someone Else"')), jsonb_build_object('sellers', j)); bad := bad || E'\n' || upper('a seller''s name once it is with them') || ' WAS ALLOWED'; exception when others then if position('gone to be signed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller''s name once it is with them') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_doc_save(%L, %L, %L, %L)', pid, o1, jsonb_build_object('sellers', j - 0), jsonb_build_object('sellers', j)); bad := bad || E'\n' || upper('one seller fewer once it is with them') || ' WAS ALLOWED'; exception when others then if position('gone to be signed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one seller fewer once it is with them') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce(( (public.agent_doc_save(pid, o1, jsonb_build_object('sellers', jsonb_set(j, '{0,email}', '"new.rb@example.com"')), jsonb_build_object('sellers', j))->>'ok')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller''s email once it is with them'); end if;
  if coalesce(( exists (select 1 from public.property_people where property_id = pid and email = 'new.rb@example.com') and public.agent_doc_read(pid, o1)->>'print' = pr), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and nothing on the paper moves'); end if;
  -- a second one for the same home starts afresh, and the first keeps its own
  j := public.agent_doc_home(pid, null); if coalesce(( j->'now'->>'holder' = '' and (select doc->>'holder' = 'nzret' from public.property_offers where id = o1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another for the same home'); end if;

  raise exception 'ROLLBACK % checks as expected, nothing kept.%', n_ok, case when bad = '' then '' else ' WRONG:' || bad end;
end $t$;
