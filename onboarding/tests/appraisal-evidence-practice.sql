-- Rollback test for migration 135 (the written appraisal goes into the agreement). tests/appraisal-evidence-rollback.js puts the whole migration inside the block, so one
-- statement applies it, runs the checks and then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented homes and people only; no email.
do $t$
declare bad text := ''; n_ok int := 0; u uuid[]; agent text; owner1 text; owner2 text; j jsonb; td date := (now() at time zone 'Pacific/Auckland')::date; pid uuid; pid2 uuid; aid uuid; aid2 uuid; sid uuid; chain uuid; l text; dy text;
  d1 uuid; d2 uuid; s1 uuid; s2 uuid; s3 uuid; s4 uuid; o1 uuid; p1 uuid; p2 uuid; snap jsonb; b_agr text; b_sig text; b_snaps text; b_funcs text; b_trg text; b_pol text; b_tab text; old_at timestamptz;
  ans jsonb := '{"guide":["0","1","2","3","4","5","6","7"],"acks":["0","1","2","3","4","5","6","7","8","9","10"],"pBed":"3"}';
begin
  u := array['00000000-0000-4000-8000-000000001350', '00000000-0000-4000-8000-000000001351', '00000000-0000-4000-8000-000000001352']::uuid[];
  insert into auth.users (id, email) values (u[1], 'rb-u1@example.com'), (u[2], 'rb-u2@example.com'), (u[3], 'rb-u3@example.com');
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', u[1], 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text; owner1 := jsonb_build_object('sub', u[2], 'email', 'rb-one@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  owner2 := jsonb_build_object('sub', u[3], 'email', 'rb-two@example.com', 'role', 'authenticated', 'aal', 'aal1')::text; perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address) values ('9 Rbhome Street, Rbvale') returning id into pid; insert into public.properties (address) values ('8 Rbhome Street, Rbvale') returning id into pid2;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbone', 'Robin', 'rb-one@example.com', 'owner'), (pid, 2, 'Riley Rbtwo', 'Riley', 'rb-two@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, jsonb_build_object('v', 1, 'method', 'deadline', 'priorities', public.ap_pri_set(null)),
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}],"method":{"key":"deadline","name":"Deadline sale","text":""}}', '[]') returning id into aid;
  j := public.agent_appraisal_send(aid, array['rb-one@example.com', 'rb-two@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim'); sid := (j->>'snapshot_id')::uuid; chain := (j->>'chain_id')::uuid;
  l := 'https://packages.dunnerstunner.co.nz/onboarding/?appraisal=' || chain || '&v='; dy := to_char(td, 'YYYY-MM-DD');
  -- one from before this, with the link, that somebody has signed
  insert into public.agreements (ref, property_id, address, status, sent_at, legal, config, answers) values ('RB-135-OLD', pid, '9 Rbhome Street, Rbvale', 'draft', now(), '{"choice":"have"}', jsonb_build_object('pct', '1', 'appr', 'done', 'apprUrl', l || '1'), ans) returning id into o1;
  insert into public.agreement_people (agreement_id, legal_name, email, position, user_id, signed_at) values (o1, 'Robin Rbone', 'rb-one@example.com', 1, u[2], now()); update public.agreements set status = 'signed', signed_at = now() where id = o1;
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_agr from public.agreements q; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_sig from public.signatures q; select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_snaps from public.appraisal_snapshots q;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'guard_agreement_appr_link';
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into b_trg from pg_trigger where not tgisinternal; select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) into b_pol from pg_policies q where schemaname = 'public';
  select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) into b_tab from information_schema.columns c where c.table_schema = 'public';

set local lock_timeout = '5s';   -- never queue behind a long piece of work, with signers queuing behind this

create or replace function public.appraisal_link_of(p_chain uuid, p_version int) returns text language sql immutable set search_path = public as $$
  select 'https://packages.dunnerstunner.co.nz/onboarding/?appraisal=' || p_chain::text || '&v=' || p_version::text $$;
create or replace function public.appraisal_link_on(p_link text) returns text language sql stable security definer set search_path = public as $$
  select to_char(s.sent_at at time zone 'Pacific/Auckland', 'YYYY-MM-DD') from public.appraisal_snapshots s
   where coalesce(p_link, '') ~ '^https://packages\.dunnerstunner\.co\.nz/onboarding/\?appraisal=[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}&v=[1-9][0-9]{0,3}$'
     and s.chain_id = (substring(p_link from 'appraisal=([0-9a-f-]{36})'))::uuid and s.version = (substring(p_link from '&v=([0-9]+)$'))::int $$;

create or replace function public.guard_agreement_appr_link() returns trigger
language plpgsql security definer set search_path = public as $$
declare nv jsonb := coalesce(new.config, '{}'::jsonb)->'apprUrl'; ov jsonb := case when tg_op = 'UPDATE' then coalesce(old.config, '{}'::jsonb)->'apprUrl' end;
  signed boolean := tg_op = 'UPDATE' and exists (select 1 from public.agreement_people where agreement_id = new.id and signed_at is not null); dy text; moves boolean := false;
begin
  if jsonb_typeof(nv) is distinct from 'string' or not public.appraisal_link_like(nv #>> '{}') then   -- free text, as today: no day of ours beside it
    if not signed and coalesce(new.config->>'apprOn', '') <> '' then new.config := new.config - 'apprOn'; end if;
    return new;
  end if;
  if nv is not distinct from ov then
    if tg_op = 'UPDATE' and new.property_id is distinct from old.property_id and not public.agreement_appr_link_ok(nv #>> '{}', new.property_id) then
      raise exception 'That isn''t the permanent link of an appraisal sent for this property. Use "Use the latest sealed appraisal", or type a different address';
    end if;
  else
    moves := tg_op = 'UPDATE' and not signed and old.status in ('sent', 'parked') and new.status = old.status and public.appraisal_link_on(ov #>> '{}') is not null
      and split_part(ov #>> '{}', '&v=', 1) = split_part(nv #>> '{}', '&v=', 1) and public.appraisal_link_on(nv #>> '{}') is not null and split_part(nv #>> '{}', '&v=', 2)::int > split_part(ov #>> '{}', '&v=', 2)::int;
    if tg_op = 'UPDATE' and not moves and (old.status <> 'draft' or new.status <> 'draft' or signed) then
      raise exception 'An appraisal link can only be added on a draft agreement that hasn''t been sent or signed';
    end if;
    if tg_op = 'INSERT' and new.status <> 'draft' then raise exception 'An appraisal link can only be added on a draft agreement'; end if;
    if not public.agreement_appr_link_ok(nv #>> '{}', new.property_id) then
      raise exception 'That isn''t the permanent link of an appraisal sent for this property. Use "Use the latest sealed appraisal", or type a different address';
    end if;
  end if;
  if not signed then dy := public.appraisal_link_on(nv #>> '{}');
    if new.config->>'apprOn' is distinct from dy then new.config := case when dy is null then new.config - 'apprOn' else new.config || jsonb_build_object('apprOn', dy) end; end if; end if;
  return new;
end $$;

create or replace function public.agreement_appraisal_for(p_property uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select case when public.is_agent() then (
    select jsonb_build_object('link', public.appraisal_link_of(s.chain_id, s.version), 'on', to_char(s.sent_at at time zone 'Pacific/Auckland', 'YYYY-MM-DD'), 'version', s.version)
      from public.appraisal_snapshots s where s.property_id = p_property and s.sealed_at is not null and public.timeline_in_cycle(p_property, s.sent_at) and not public.appraisal_withdrawn(s.id)
       and not exists (select 1 from public.record_shelf h where h.kind = 'appraisal' and h.record_id = s.appraisal_id) order by s.sent_at desc, s.version desc limit 1) end $$;

create or replace function public.agent_agreement_appraisal(p_id uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare g public.agreements; u text; x jsonb; s public.appraisal_snapshots;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into g from public.agreements where id = p_id for no key update;
  if g.id is null or g.status <> 'draft' or exists (select 1 from public.agreement_people where agreement_id = g.id and signed_at is not null) or exists (select 1 from public.lawyer_links where agreement_id = g.id)
     or coalesce(g.config->>'appr', 'done') = 'pending' or coalesce(g.config->>'apprHow', '') <> '' then return null; end if;
  u := btrim(coalesce(g.config->>'apprUrl', ''));
  if u = '' then x := public.agreement_appraisal_for(g.property_id);
  elsif public.appraisal_link_on(u) is not null then   -- ours already: the newest version of that same appraisal, and its day if it has none
    select * into s from public.appraisal_snapshots v where v.chain_id = (substring(u from 'appraisal=([0-9a-f-]{36})'))::uuid and v.property_id = g.property_id and not public.appraisal_withdrawn(v.id) order by v.version desc limit 1;
    if s.id is not null then x := jsonb_build_object('link', public.appraisal_link_of(s.chain_id, s.version), 'on', public.appraisal_link_on(public.appraisal_link_of(s.chain_id, s.version)), 'version', s.version); end if;
  end if;
  if x is null or (x->>'link' = u and g.config->>'apprOn' is not distinct from x->>'on') then return null; end if;
  update public.agreements set config = coalesce(config, '{}'::jsonb) || jsonb_build_object('appr', 'done', 'apprUrl', x->'link', 'apprOn', x->'on') where id = g.id returning * into g;
  perform public.log_event(g.id, coalesce(auth.jwt()->>'email', 'agent'), 'appraisal_link', jsonb_build_object('now', 'version ' || (x->>'version')));
  return to_jsonb(g);
end $$;

create or replace function public.appraisal_link_follows() returns trigger language plpgsql security definer set search_path = public as $$
declare a record; l text := public.appraisal_link_of(new.chain_id, new.version);
begin
  for a in select g.id, g.config->>'apprUrl' as was from public.agreements g where g.property_id = new.property_id and g.status in ('draft', 'sent', 'parked') and coalesce(g.config->>'appr', '') <> 'pending'
      and split_part(g.config->>'apprUrl', '&v=', 1) = split_part(l, '&v=', 1) and public.appraisal_link_on(g.config->>'apprUrl') is not null order by g.id for no key update loop
    if exists (select 1 from public.agreement_people p where p.agreement_id = a.id and p.signed_at is not null) then continue; end if;
    update public.agreements set config = config || jsonb_build_object('apprUrl', l) where id = a.id;
    perform public.log_event(a.id, coalesce(auth.jwt()->>'email', 'agent'), 'appraisal_link', jsonb_build_object('now', 'version ' || new.version, 'was', 'before that, version ' || split_part(a.was, '&v=', 2)));
  end loop;
  return new;
end $$;
create trigger appraisal_snapshots_follow after insert on public.appraisal_snapshots for each row execute function public.appraisal_link_follows();

revoke all on function public.appraisal_link_of(uuid, int), public.appraisal_link_on(text), public.agreement_appraisal_for(uuid), public.agent_agreement_appraisal(uuid), public.appraisal_link_follows() from public, anon, authenticated;
grant execute on function public.agreement_appraisal_for(uuid), public.agent_agreement_appraisal(uuid) to authenticated;

  -- ── what it leaves alone ──
  if coalesce(( b_agr = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.agreements q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no agreement changed'); end if; if coalesce(( b_sig = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no signature changed'); end if;
  if coalesce(( b_snaps = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.appraisal_snapshots q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no sent copy changed'); end if;
  if coalesce(( b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('guard_agreement_appr_link', 'appraisal_link_of', 'appraisal_link_on', 'agreement_appraisal_for', 'agent_agreement_appraisal', 'appraisal_link_follows'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no other function changed'); end if;
  if coalesce(( b_trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal and tgname <> 'appraisal_snapshots_follow')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one trigger added and none changed'); end if;
  if coalesce(( b_pol = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) from pg_policies q where schemaname = 'public')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no policy changed'); end if;
  if coalesce(( b_tab = (select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) from information_schema.columns c where c.table_schema = 'public')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no table and no column added'); end if;
  if coalesce(( (select string_agg(p.proname, ',' order by p.proname) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('appraisal_link_of', 'appraisal_link_on', 'agreement_appraisal_for', 'agent_agreement_appraisal', 'appraisal_link_follows')
    and has_function_privilege('authenticated', p.oid, 'execute')) = 'agent_agreement_appraisal,agreement_appraisal_for' and not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('appraisal_link_of', 'appraisal_link_on', 'agreement_appraisal_for', 'agent_agreement_appraisal', 'appraisal_link_follows') and has_function_privilege('anon', p.oid, 'execute'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('only the two Tim''s page asks for can be called'); end if;

  -- ── it goes in by itself, on a draft ──
  execute 'set local role authenticated'; j := public.agreement_appraisal_for(pid); execute 'reset role'; if coalesce(( j = jsonb_build_object('link', l || '1', 'on', dy, 'version', 1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the one sent to them, with its day'); end if; if coalesce(( public.agreement_appraisal_for(pid2) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('none for another home'); end if;
  insert into public.agreements (ref, property_id, address, status, config, answers) values ('RB-135-D1', pid, '9 Rbhome Street, Rbvale', 'draft', '{"pct":"1","appr":"done"}', ans) returning id into d1;
  execute 'set local role authenticated'; j := public.agent_agreement_appraisal(d1); execute 'reset role';
  if coalesce(( j->'config' = jsonb_build_object('pct', '1', 'appr', 'done', 'apprUrl', l || '1', 'apprOn', dy) and (select to_jsonb(a) = j from public.agreements a where a.id = d1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('put in when he opens it'); end if; if coalesce(( (select count(*) = 1 from public.agreement_events where agreement_id = d1 and kind = 'appraisal_link' and detail->>'now' = 'version 1')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and noted'); end if;
  if coalesce(( public.agent_agreement_appraisal(d1) is null and (select count(*) = 1 from public.agreement_events where agreement_id = d1 and kind = 'appraisal_link')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('opened again: nothing to do'); end if;
  update public.agreements set config = config || '{"pct":"2"}' where id = d1; if coalesce(( (select config->>'apprUrl' = l || '1' and config->>'apprOn' = dy and config->>'pct' = '2' from public.agreements where id = d1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his other changes leave it alone'); end if;
  update public.agreements set config = config || '{"apprOn":"2001-01-01"}' where id = d1; if coalesce(( (select config->>'apprOn' = dy from public.agreements where id = d1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the day can''t be typed'); end if;
  update public.agreements set config = config || '{"apprUrl":"Relab report 12"}' where id = d1; if coalesce(( (select config->>'apprUrl' = 'Relab report 12' and not config ? 'apprOn' from public.agreements where id = d1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an address of his own has no day of ours'); end if; if coalesce(( public.agent_agreement_appraisal(d1) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and is never replaced'); end if;
  update public.agreements set config = (config - 'apprUrl') || '{"appr":"pending"}' where id = d1; if coalesce(( public.agent_agreement_appraisal(d1) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('still to come: left out'); end if;
  update public.agreements set config = config || '{"appr":"done","apprHow":"printed"}' where id = d1; if coalesce(( public.agent_agreement_appraisal(d1) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('given another way: left out'); end if;
  update public.agreements set config = config - 'apprHow' where id = d1; insert into public.lawyer_links (agreement_id, lawyer_name, email, token, expires_at) values (d1, 'RB Lawyer', 'rb-law@example.com', 'rb-135-token', now() + interval '1 day'); if coalesce(( public.agent_agreement_appraisal(d1) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('with a lawyer: only he changes it'); end if; delete from public.lawyer_links where agreement_id = d1;
  insert into public.record_shelf (kind, record_id, state) values ('appraisal', aid, 'archived'); if coalesce(( public.agent_agreement_appraisal(d1) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('put away: not used'); end if; delete from public.record_shelf where record_id = aid;
  update public.properties set cycle_at = now() + interval '1 second' where id = pid; if coalesce(( public.agent_agreement_appraisal(d1) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('from an earlier sale of the home: not used'); end if; update public.properties set cycle_at = null where id = pid;
  if coalesce(( public.agent_agreement_appraisal(o1) is null and (select not config ? 'apprOn' from public.agreements where id = o1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the one signed before this is left alone'); end if;
  perform set_config('request.jwt.claims', owner1, true); execute 'set local role authenticated'; if coalesce(( public.agreement_appraisal_for(pid) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller is told nothing'); end if; begin execute  format('select public.agent_agreement_appraisal(%L)', d1); bad := bad || E'\n' || upper('a seller can''t use it') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller can''t use it') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; execute 'reset role'; perform set_config('request.jwt.claims', agent, true);
  j := public.agent_agreement_appraisal(d1); if coalesce(( j->'config'->>'apprUrl' = l || '1'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('back in'); end if;

  -- ── out to be signed: 037's rule still holds ──
  insert into public.agreements (ref, property_id, address, status, sent_at, legal, config, answers) select 'RB-135-S' || n, pid, '9 Rbhome Street, Rbvale', 'draft', null, '{"choice":"have"}', jsonb_build_object('pct', '1', 'appr', case n when 4 then 'pending' else 'done' end, 'apprUrl', case n when 3 then 'https://example.com/rb' else l || '1' end), ans from generate_series(1, 4) n;
  select id into s1 from public.agreements where ref = 'RB-135-S1'; select id into s2 from public.agreements where ref = 'RB-135-S2'; select id into s3 from public.agreements where ref = 'RB-135-S3'; select id into s4 from public.agreements where ref = 'RB-135-S4';
  insert into public.agreement_people (agreement_id, legal_name, email, position, user_id) select x, 'Robin Rbone', 'rb-one@example.com', 1, u[2] from unnest(array[s1, s2, s3, s4]) x; insert into public.agreement_people (agreement_id, legal_name, email, position, user_id) select x, 'Riley Rbtwo', 'rb-two@example.com', 2, u[3] from unnest(array[s1, s2, s3, s4]) x;
  update public.agreements set status = 'sent', sent_at = now() where id in (s1, s2, s3, s4); if coalesce(( (select config->>'apprOn' = dy from public.agreements where id = s1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a new one has its day from the start'); end if; if coalesce(( public.agent_agreement_appraisal(s1) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sent: only he changes it'); end if;
  select id into p1 from public.agreement_people where agreement_id = s2 and position = 1; select id into p2 from public.agreement_people where agreement_id = s2 and position = 2;
  begin execute  format('update public.agreements set config = config || jsonb_build_object(''apprUrl'', %L) where id = %L', l || '1', s3); bad := bad || E'\n' || upper('no link put on one that is out') || ' WAS ALLOWED'; exception when others then if position('only be added on a draft' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no link put on one that is out') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('update public.agreements set config = config || jsonb_build_object(''apprUrl'', %L) where id = %L', l || '7', s1); bad := bad || E'\n' || upper('a version that was never sent') || ' WAS ALLOWED'; exception when others then if position('only be added on a draft' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a version that was never sent') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  select jsonb_build_object('address', a.address, 'legal_choice', 'have', 'config', a.config, 'answers', a.answers, 'people', '[{"legal_name":"Robin Rbone","email":"rb-one@example.com"},{"legal_name":"Riley Rbtwo","email":"rb-two@example.com"}]'::jsonb, 'signer', '{"name":"Robin Rbone","email":"rb-one@example.com"}'::jsonb) into snap from public.agreements a where a.id = s2;
  perform set_config('request.jwt.claims', owner1, true); perform public.vendor_sign(s2, 'agreements/' || s2 || '/signatures/rb1.png', snap, 'RB'); perform set_config('request.jwt.claims', agent, true); if coalesce(( (select signed_at is not null from public.agreement_people where id = p1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the first of two has signed one of them'); end if;

  -- ── a newer version is sent ──
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_agr from public.agreements q where q.id not in (d1, s1);
  aid2 := (public.agent_appraisal_new_version(aid)->>'appraisal_id')::uuid; perform public.agent_appraisal_send(aid2, array['rb-one@example.com', 'rb-two@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\n[the appraisal link]\n\nTim');
  if coalesce(( (select version = 2 and chain_id = chain from public.appraisal_snapshots where appraisal_id = aid2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sent the way he sends one'); end if;
  if coalesce(( (select config->>'apprUrl' = l || '2' and config->>'apprOn' = dy from public.agreements where id = d1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the draft names it'); end if; if coalesce(( (select config->>'apprUrl' = l || '2' and config->>'apprOn' = dy and status = 'sent' and answers = ans and config->>'pct' = '1' from public.agreements where id = s1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('so does the one out to be signed, and nothing else of it changed'); end if;
  if coalesce(( (select count(*) = 2 from public.agreement_events where kind = 'appraisal_link' and detail->>'was' = 'before that, version 1' and detail->>'now' = 'version 2' and agreement_id in (d1, s1))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('noted on both'); end if;
  if coalesce(( b_agr = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.agreements q where q.id not in (d1, s1))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one someone has signed, one with his own address, one still to come and every other agreement stay as they were'); end if;
  begin execute  format('update public.agreements set config = config || jsonb_build_object(''apprUrl'', %L) where id = %L', l || '1', s1); bad := bad || E'\n' || upper('never back to an older one') || ' WAS ALLOWED'; exception when others then if position('only be added on a draft' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('never back to an older one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('update public.agreements set config = config || jsonb_build_object(''apprUrl'', %L) where id = %L', l || '2', s2); bad := bad || E'\n' || upper('nor on a signed one') || ' WAS ALLOWED'; exception when others then if position('hasn''t been sent or signed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor on a signed one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('update public.agreements set config = config - ''apprUrl'' where id = %L', s2); bad := bad || E'\n' || upper('nor taken off a signed one') || ' WAS ALLOWED'; exception when others then if position('terms can no longer be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor taken off a signed one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('update public.agreements set config = config || ''{"apprOn":"2001-01-01"}'' where id = %L', s2); bad := bad || E'\n' || upper('nor its day') || ' WAS ALLOWED'; exception when others then if position('terms can no longer be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor its day') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  -- whoever had it open signs to what it says now, never to the version before
  perform set_config('request.jwt.claims', owner1, true); begin execute  format('select public.vendor_sign(%L, ''x'', %L::jsonb, ''RB'')', s1, snap); bad := bad || E'\n' || upper('read before the newer version: they look again') || ' WAS ALLOWED'; exception when others then if position('changed just now, so nothing was signed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('read before the newer version: they look again') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; select snap || jsonb_build_object('config', a.config) into snap from public.agreements a where a.id = s1;
  perform public.vendor_sign(s1, 'agreements/' || s1 || '/signatures/rb1.png', snap, 'RB'); perform set_config('request.jwt.claims', owner2, true); perform public.vendor_sign(s1, 'agreements/' || s1 || '/signatures/rb2.png', snap || '{"signer":{"name":"Riley Rbtwo","email":"rb-two@example.com"}}', 'RB'); perform set_config('request.jwt.claims', agent, true);
  if coalesce(( (select status = 'signed' from public.agreements where id = s1) and (select count(*) = 2 and bool_and(snapshot->'config'->>'apprUrl' = l || '2' and snapshot->'config'->>'apprOn' = dy) from public.signatures where agreement_id = s1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('both signed it, with the version and its day in what each of them signed'); end if;
  insert into public.appraisal_views (property_id, title, address, setup, fields, sections) select property_id, title, address, setup, fields, sections from public.appraisal_views where id = aid returning id into aid2;
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, paths, recipients, sent_by, sent_at, seal_sha256) select aid2, chain_id, property_id, 3, content, paths, recipients, sent_by, timestamptz '2027-01-03 11:30:00+00', repeat('3', 64) from public.appraisal_snapshots where id = sid;
  if coalesce(( (select config->>'apprUrl' = l || '2' from public.agreements where id = s1) and (select config->>'apprUrl' = l || '3' and config->>'apprOn' = '2027-01-04' from public.agreements where id = d1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a version after that: the signed one stays, the draft moves on, with the day it was in New Zealand'); end if;

  -- ── withdrawn ── the signers can still open theirs; the draft lets go of it, and its day; a version after that goes in again
  perform public.agent_appraisal_withdraw(chain, 3, 'market', 'RB: the market has moved.', '', array[d1]); if coalesce(( (select not config ? 'apprUrl' and not config ? 'apprOn' from public.agreements where id = d1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('withdrawn: off the draft, and its day'); end if; if coalesce(( public.agent_agreement_appraisal(d1) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing to put in its place'); end if;
  if coalesce(( (select config->>'apprUrl' = l || '2' and config->>'apprOn' = dy from public.agreements where id = s1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the signed one still names it'); end if; if coalesce(( (select public.appraisal_signed_ok(x.id, 'rb-one@example.com', u[2]) and public.appraisal_signed_ok(x.id, 'rb-two@example.com', u[3]) from public.appraisal_snapshots x where x.chain_id = chain and x.version = 2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and the ones who signed can open that version'); end if;
  if coalesce(( (select not public.appraisal_signed_ok(x.id, 'rb-stranger@example.com', null) from public.appraisal_snapshots x where x.chain_id = chain and x.version = 2) and (select not public.appraisal_signed_ok(x.id, 'rb-one@example.com', u[2]) from public.appraisal_snapshots x where x.chain_id = chain and x.version = 3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and nobody else, and no other version'); end if;
  insert into public.appraisal_views (property_id, title, address, setup, fields, sections) select property_id, title, address, setup, fields, sections from public.appraisal_views where id = aid returning id into aid2;
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, paths, recipients, sent_by, sent_at, seal_sha256) select aid2, chain_id, property_id, 4, content, paths, recipients, sent_by, now() + interval '1 second', repeat('4', 64) from public.appraisal_snapshots where id = sid;
  j := public.agent_agreement_appraisal(d1); if coalesce(( j->'config'->>'apprUrl' = l || '4'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a new version after that goes in when he opens it'); end if;
  -- another home's agreement never takes it, and moving one to another home is refused as it was
  insert into public.agreements (ref, property_id, address, status, config, answers) values ('RB-135-D2', pid2, '8 Rbhome Street, Rbvale', 'draft', '{"appr":"done"}', ans) returning id into d2; if coalesce(( public.agent_agreement_appraisal(d2) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another home has none'); end if;
  begin execute  format('update public.agreements set config = config || jsonb_build_object(''apprUrl'', %L) where id = %L', l || '4', d2); bad := bad || E'\n' || upper('another home''s appraisal') || ' WAS ALLOWED'; exception when others then if position('sent for this property' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another home''s appraisal') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('update public.agreements set property_id = %L where id = %L', pid2, d1); bad := bad || E'\n' || upper('moved to another home with it') || ' WAS ALLOWED'; exception when others then if position('sent for this property' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('moved to another home with it') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  raise exception 'ROLLBACK ok=% wrong=[%]', n_ok, bad;
end $t$;
