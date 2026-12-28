-- Rollback test for migration 117 (tenure in the comparison). tests/tenure-rollback.js puts the whole migration inside the block, so one statement
-- applies it, runs the checks and then raises, which undoes it all: no column, no function, no row is kept. A line in CAPITALS means something was wrong.
-- Written to run on the local stand-in (tests/seal-build.sh) and, once Tim says "ready", as the practice run on live. It writes invented homes only
-- (every address marked RB), prints true and false only, and sends no email (its test send only writes rows).
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; e jsonb; td date := (now() at time zone 'Pacific/Auckland')::date;
  pid uuid; aid uuid; aid2 uuid; nid uuid; sid uuid; s1 uuid; s2 uuid; h1 uuid; c1 uuid; c2 uuid; c3 uuid; c4 uuid; c5 uuid; c0 uuid; cl uuid; sent0 jsonb;
who text := (select u.id::text from auth.users u join public.agents a on lower(u.email) = lower(a.email) limit 1);
  agent text; b_views text; b_comps text; b_snaps text; b_sales text; b_homes text; b_funcs text; b_pol text; b_trg text; b_acl text;
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', coalesce(who, '00000000-0000-4000-8000-0000000000e4'), 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  -- a copy sent before 117 (look 14)
  insert into public.properties (address) values ('RB 9 Rbhome Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB sent', 'RB 9 Rbhome Street, Rbvale', 'Robin', 'draft', td, '{"v":1}',
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on) values (aid, 1, 'sold', 'RB 12 Sample Street', 'Rbvale', 600000, td - 10) returning id into c0;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim'); sid := (j->>'snapshot_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  select content into sent0 from public.appraisal_snapshots where id = sid;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_views from public.appraisal_views q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_comps from public.appraisal_comps q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_snaps from public.appraisal_snapshots q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_sales from public.market_sales q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_homes from public.for_sale_homes q;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('ap_subject', 'agent_appraisal_new_version', 'appraisal_snapshot_build');
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into b_pol from pg_policies q;
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into b_trg from pg_trigger where not tgisinternal;
  select string_agg(proname || coalesce(proacl::text, ''), ',' order by proname) into b_acl from pg_proc where pronamespace = 'public'::regnamespace and proname in ('ap_subject', 'agent_appraisal_new_version', 'appraisal_snapshot_build');

  set local lock_timeout = '5s';
do $x$ begin
  if md5((select prosrc from pg_proc where oid = 'public.ap_subject(jsonb,boolean)'::regprocedure)) <> '664d72b8e182adadee924c6c153965be'
     or md5((select prosrc from pg_proc where oid = 'public.agent_appraisal_new_version(uuid)'::regprocedure)) <> 'cd2c6a15d4a94b31bb48432f32608a51'
     or md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> 'be3cdf2c19df91fb557f1c9023f36f8b' then
    raise exception 'A function this migration replaces has changed since it was written. Bring its new lines in first';
  end if;
end $x$;

alter table public.market_sales add column tenure text, add column tenure_source text,
  add constraint market_sales_tenure_ok check ((tenure is null) = (tenure_source is null) and (tenure is null or tenure in ('Freehold', 'Leasehold', 'Cross-lease', 'Unit title', 'Company share')) and (tenure_source is null or tenure_source in ('linz', 'tim')));
alter table public.for_sale_homes add column tenure text, add column tenure_source text,
  add constraint for_sale_homes_tenure_ok check ((tenure is null) = (tenure_source is null) and (tenure is null or tenure in ('Freehold', 'Leasehold', 'Cross-lease', 'Unit title', 'Company share')) and (tenure_source is null or tenure_source in ('linz', 'tim')));
alter table public.appraisal_comps add column tenure text, add column tenure_source text,
  add constraint appraisal_comps_tenure_ok check ((tenure is null) = (tenure_source is null) and (tenure is null or tenure in ('Freehold', 'Leasehold', 'Cross-lease', 'Unit title', 'Company share')) and (tenure_source is null or tenure_source in ('linz', 'tim')));
comment on column public.market_sales.tenure is '117: how the land is owned. From the LINZ land records or Tim (tenure_source)';
comment on column public.for_sale_homes.tenure is '117: how the land is owned. From the LINZ land records or Tim (tenure_source)';
comment on column public.appraisal_comps.tenure is '117: how the land is owned, shown beside the sellers'' own. From the LINZ land records or Tim (tenure_source, his alone: never sealed)';

create function public.tenure_same_home(p_addr1 text, p_sub1 text, p_addr2 text, p_sub2 text) returns boolean language sql immutable set search_path = public as $$
  select coalesce(public.sales_addr_key(p_addr1, p_sub1), lower(btrim(coalesce(p_addr1, '') || ', ' || coalesce(p_sub1, ''))))
       = coalesce(public.sales_addr_key(p_addr2, p_sub2), lower(btrim(coalesce(p_addr2, '') || ', ' || coalesce(p_sub2, '')))) $$;

create function public.tenure_address_moved() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.tenure_source = 'linz' and new.tenure is not distinct from old.tenure and (new.address, new.suburb) is distinct from (old.address, old.suburb)
     and not public.tenure_same_home(new.address, new.suburb, old.address, old.suburb) then
    new.tenure := null; new.tenure_source := null;
  end if;
  return new;
end $$;
create trigger market_sales_tenure before update of address, suburb on public.market_sales for each row execute function public.tenure_address_moved();
create trigger for_sale_homes_s_tenure before update of address, suburb on public.for_sale_homes for each row execute function public.tenure_address_moved();

create function public.appraisal_comp_tenure() returns trigger language plpgsql security definer set search_path = public as $$
declare joined_sale boolean; joined_home boolean; t record;
begin
  if exists (select 1 from public.appraisal_views v where v.id = new.appraisal_id and v.status = 'sent') then return new; end if;
  if tg_op = 'UPDATE' and new.tenure_source = 'linz' and new.tenure is not distinct from old.tenure and (new.address, new.suburb) is distinct from (old.address, old.suburb)
     and not public.tenure_same_home(new.address, new.suburb, old.address, old.suburb) then
    new.tenure := null; new.tenure_source := null;
  end if;
  joined_sale := new.sale_id is not null and (tg_op = 'INSERT' or new.sale_id is distinct from old.sale_id);
  joined_home := new.for_sale_id is not null and (tg_op = 'INSERT' or new.for_sale_id is distinct from old.for_sale_id);
  if joined_sale then
    select s.tenure, s.tenure_source, s.address, s.suburb into t from public.market_sales s where s.id = new.sale_id;
    if t.tenure is not null and new.tenure is null and (t.tenure_source = 'tim' or public.tenure_same_home(new.address, new.suburb, t.address, t.suburb)) then
      new.tenure := t.tenure; new.tenure_source := t.tenure_source;
    elsif t.tenure is null and new.tenure is not null and (new.tenure_source = 'tim' or public.tenure_same_home(new.address, new.suburb, t.address, t.suburb)) then
      update public.market_sales set tenure = new.tenure, tenure_source = new.tenure_source where id = new.sale_id and tenure is null;
    end if;
  end if;
  if joined_home then
    select h.tenure, h.tenure_source, h.address, h.suburb into t from public.for_sale_homes h where h.id = new.for_sale_id;
    if t.tenure is not null and new.tenure is null and (t.tenure_source = 'tim' or public.tenure_same_home(new.address, new.suburb, t.address, t.suburb)) then
      new.tenure := t.tenure; new.tenure_source := t.tenure_source;
    elsif t.tenure is null and new.tenure is not null and (new.tenure_source = 'tim' or public.tenure_same_home(new.address, new.suburb, t.address, t.suburb)) then
      update public.for_sale_homes set tenure = new.tenure, tenure_source = new.tenure_source where id = new.for_sale_id and tenure is null;
    end if;
  end if;
  return new;
end $$;
create trigger appraisal_comps_c_tenure before insert or update on public.appraisal_comps for each row execute function public.appraisal_comp_tenure();

create function public.agent_comp_tenure(p_comp uuid, p_tenure text, p_source text default 'tim', p_address text default null, p_suburb text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.appraisal_comps; kept boolean := false;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_source is null or p_source not in ('tim', 'linz') then raise exception 'Unknown source'; end if;
  if p_tenure is null or p_tenure not in ('Freehold', 'Leasehold', 'Cross-lease', 'Unit title', 'Company share') then raise exception 'Pick a tenure from the list'; end if;
  select * into c from public.appraisal_comps where id = p_comp for update;
  if not found then raise exception 'That comparable isn''t there any more'; end if;
  if exists (select 1 from public.appraisal_views v where v.id = c.appraisal_id and v.status = 'sent') then raise exception 'This appraisal has been sent, and a sent copy never changes'; end if;
  if p_source = 'tim' or (c.tenure_source is distinct from 'tim' and public.tenure_same_home(c.address, c.suburb, p_address, p_suburb)) then
    kept := true;
    update public.appraisal_comps set tenure = p_tenure, tenure_source = p_source where id = c.id;
    update public.market_sales s set tenure = p_tenure, tenure_source = p_source where s.id = c.sale_id and (s.tenure, s.tenure_source) is distinct from (p_tenure, p_source)
       and (p_source = 'tim' or (s.tenure_source is distinct from 'tim' and public.tenure_same_home(c.address, c.suburb, s.address, s.suburb)));
    update public.for_sale_homes h set tenure = p_tenure, tenure_source = p_source where h.id = c.for_sale_id and (h.tenure, h.tenure_source) is distinct from (p_tenure, p_source)
       and (p_source = 'tim' or (h.tenure_source is distinct from 'tim' and public.tenure_same_home(c.address, c.suburb, h.address, h.suburb)));
    if p_source = 'tim' then
      update public.appraisal_comps o set tenure = p_tenure, tenure_source = 'tim' where o.id <> c.id and (o.sale_id = c.sale_id or o.for_sale_id = c.for_sale_id) and o.tenure_source is distinct from 'tim'
         and not exists (select 1 from public.appraisal_views v where v.id = o.appraisal_id and v.status = 'sent');
    end if;
  end if;
  return (select jsonb_build_object('id', x.id, 'tenure', x.tenure, 'tenure_source', x.tenure_source, 'kept', kept) from public.appraisal_comps x where x.id = c.id);
end $$;

do $x$
declare d text;
begin
  d := pg_get_functiondef('public.ap_subject(jsonb,boolean)'::regprocedure);
  d := replace(d, '''parking'', ''cv'')', '''parking'', ''cv'', ''tenure'')');
  d := replace(d, 'coalesce(p_cv, false))' || E'\n', 'coalesce(p_cv, false)) and (k <> ''tenure'' or v #>> ''{}'' in (''Freehold'', ''Leasehold'', ''Cross-lease'', ''Unit title'', ''Company share''))' || E'\n');
  execute d;
  d := pg_get_functiondef('public.agent_appraisal_new_version(uuid)'::regprocedure);
  d := replace(d, 'gathered_at, photo_hints)' || E'\n', 'gathered_at, photo_hints, tenure, tenure_source)' || E'\n');
  d := replace(d, 'c.gathered_at, c.photo_hints)' || E'\n', 'c.gathered_at, c.photo_hints, c.tenure, c.tenure_source)' || E'\n');
  execute d;
  d := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  d := replace(d, '''cv'', c.cv, ''agency''', '''cv'', c.cv, ''tenure'', c.tenure, ''agency''');
  d := replace(d, '''look'', 14,', '''look'', 15,');
  execute d;
  if md5((select prosrc from pg_proc where oid = 'public.ap_subject(jsonb,boolean)'::regprocedure)) <> 'be155b2ad956034554860d55983ee6bf'
     or md5((select prosrc from pg_proc where oid = 'public.agent_appraisal_new_version(uuid)'::regprocedure)) <> '23acfe4cc92f53b5acd96b14ea29f7dc'
     or md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '6dfe4b5bfdd0133152177947f3b9ef85' then
    raise exception '117: a replaced function did not come out as written';
  end if;
end $x$;

revoke all on function public.tenure_same_home(text, text, text, text), public.tenure_address_moved(), public.appraisal_comp_tenure() from public, anon, authenticated;
revoke all on function public.agent_comp_tenure(uuid, text, text, text, text) from public, anon;
grant execute on function public.agent_comp_tenure(uuid, text, text, text, text) to authenticated;

  -- ── nothing already there is changed ──
  if coalesce((
    (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_views q) = b_views and (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_snapshots q) = b_snaps
    and (select md5(coalesce(string_agg((to_jsonb(q) - 'tenure' - 'tenure_source')::text, '|' order by q.id), '')) from public.appraisal_comps q) = b_comps
    and (select md5(coalesce(string_agg((to_jsonb(q) - 'tenure' - 'tenure_source')::text, '|' order by q.id), '')) from public.market_sales q) = b_sales
    and (select md5(coalesce(string_agg((to_jsonb(q) - 'tenure' - 'tenure_source')::text, '|' order by q.id), '')) from public.for_sale_homes q) = b_homes), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no appraisal, sealed copy, comparable, sale or home for sale changed'); end if;
  if coalesce((
    (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
       and p.proname not in ('ap_subject', 'agent_appraisal_new_version', 'appraisal_snapshot_build', 'agent_comp_tenure', 'appraisal_comp_tenure', 'tenure_address_moved', 'tenure_same_home')) = b_funcs
    and (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q) = b_pol
    and (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal and tgname not in ('appraisal_comps_c_tenure', 'market_sales_tenure', 'for_sale_homes_s_tenure')) = b_trg), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no other function, policy or trigger changed'); end if;
  if coalesce(( has_function_privilege('authenticated', 'public.agent_comp_tenure(uuid,text,text,text,text)', 'execute') and not has_function_privilege('anon', 'public.agent_comp_tenure(uuid,text,text,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'public.appraisal_comp_tenure()', 'execute') and not has_function_privilege('authenticated', 'public.tenure_same_home(text,text,text,text)', 'execute') and not has_function_privilege('authenticated', 'public.tenure_address_moved()', 'execute')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('who may call what'); end if;
  if coalesce(( (select string_agg(proname || coalesce(proacl::text, ''), ',' order by proname) from pg_proc where pronamespace = 'public'::regnamespace and proname in ('ap_subject', 'agent_appraisal_new_version', 'appraisal_snapshot_build')) = b_acl), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the three changed functions can be called by exactly who could before'); end if;

  -- ── the columns take one of the five words, with where it came from, or neither ──
  insert into public.market_sales (address, suburb, sold_on, price, source) values ('RB 1 Rbone Street', 'Rbvale', td - 30, 610000, 'reinz') returning id into s1;
  insert into public.market_sales (address, suburb, sold_on, price, source) values ('RB 2 Rbtwo Street', 'Rbvale', td - 40, 620000, 'reinz') returning id into s2;
  begin execute  $q$update public.market_sales set tenure = 'Fee simple', tenure_source = 'tim' where id = $q$ || quote_literal(s1); bad := bad || E'\n' || upper('a word that isn''t ours') || ' WAS ALLOWED'; exception when others then if position('market_sales_tenure_ok' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a word that isn''t ours') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  $q$update public.market_sales set tenure = 'Freehold' where id = $q$ || quote_literal(s1); bad := bad || E'\n' || upper('a tenure with no source') || ' WAS ALLOWED'; exception when others then if position('market_sales_tenure_ok' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a tenure with no source') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  $q$update public.market_sales set tenure = 'Freehold', tenure_source = 'relab' where id = $q$ || quote_literal(s1); bad := bad || E'\n' || upper('another source') || ' WAS ALLOWED'; exception when others then if position('market_sales_tenure_ok' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another source') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── only Tim ──
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB draft', 'RB 9 Rbhome Street, Rbvale', 'Robin', 'draft', td, '{"v":1}',
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid2;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB other', 'RB 9 Rbhome Street, Rbvale', 'Robin', 'draft', td, '{"v":1}', '{}', '[]') returning id into nid;
  perform set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000000000e5","email":"rb-owner@example.com","role":"authenticated","aal":"aal2"}', true);
  begin execute  'select public.agent_comp_tenure(' || quote_literal(c0) || $q$, 'Freehold')$q$; bad := bad || E'\n' || upper('a seller') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', '', true);
  begin execute  'select public.agent_comp_tenure(' || quote_literal(c0) || $q$, 'Freehold')$q$; bad := bad || E'\n' || upper('nobody signed in') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody signed in') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', agent, true);

  -- ── what the land records say is kept with the sale, for the next appraisal ──
  c1 := (public.agent_comp_from_sale(aid2, s1)->>'id')::uuid; c2 := (public.agent_comp_from_sale(nid, s1)->>'id')::uuid;
  if coalesce(( (select tenure is null and tenure_source is null from public.appraisal_comps where id = c1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a comparable from a sale with none starts empty'); end if;
  j := public.agent_comp_tenure(c1, 'Cross-lease', 'linz', 'RB 1 Rbone Street', 'Rbvale');
  if coalesce(( j->>'tenure' = 'Cross-lease' and j->>'tenure_source' = 'linz' and (j->>'kept')::boolean and (select tenure = 'Cross-lease' and tenure_source = 'linz' from public.market_sales where id = s1) and (select tenure is null from public.appraisal_comps where id = c2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('found: kept on the comparable and the sale'); end if;
  j := public.agent_comp_tenure(c2, 'Unit title', 'linz', 'RB 99 Rbelse Street', 'Rbvale');
  if coalesce(( not (j->>'kept')::boolean and j->>'tenure' is null and (select tenure = 'Cross-lease' from public.market_sales where id = s1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an answer for another address is left out'); end if;
  delete from public.appraisal_comps where id = c2; c2 := (public.agent_comp_from_sale(nid, s1)->>'id')::uuid;
  if coalesce(( (select tenure = 'Cross-lease' and tenure_source = 'linz' from public.appraisal_comps where id = c2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the next appraisal has it already'); end if;
  -- his tap: over the land records, on the sale, and on his other draft; never the other way round
  j := public.agent_comp_tenure(c1, 'Unit title');
  if coalesce(( j->>'tenure_source' = 'tim' and (select tenure = 'Unit title' and tenure_source = 'tim' from public.market_sales where id = s1) and (select tenure = 'Unit title' and tenure_source = 'tim' from public.appraisal_comps where id = c2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his tap goes to the sale and his other draft'); end if;
  j := public.agent_comp_tenure(c1, 'Freehold', 'linz', 'RB 1 Rbone Street', 'Rbvale');
  if coalesce(( not (j->>'kept')::boolean and j->>'tenure' = 'Unit title' and (select tenure = 'Unit title' and tenure_source = 'tim' from public.market_sales where id = s1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the land records never replace his tap'); end if;
  update public.appraisal_comps set tenure = null, tenure_source = null where id = c2; j := public.agent_comp_tenure(c2, 'Freehold', 'linz', 'RB 1 Rbone Street', 'Rbvale');
  if coalesce(( (select tenure = 'Unit title' from public.market_sales where id = s1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor on the sale'); end if;
  j := public.agent_comp_tenure(c2, 'Leasehold'); if coalesce(( (select tenure = 'Unit title' from public.appraisal_comps where id = c1) and (select tenure = 'Leasehold' from public.market_sales where id = s1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his tap on one draft leaves his own tap on another'); end if;
  begin execute  'select public.agent_comp_tenure(' || quote_literal(c1) || $q$, 'Unknown')$q$; bad := bad || E'\n' || upper('a word that isn''t ours') || ' WAS ALLOWED'; exception when others then if position('Pick a tenure' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a word that isn''t ours') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  'select public.agent_comp_tenure(' || quote_literal(c1) || $q$, null)$q$; bad := bad || E'\n' || upper('no word') || ' WAS ALLOWED'; exception when others then if position('Pick a tenure' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no word') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  'select public.agent_comp_tenure(' || quote_literal(c1) || $q$, 'Freehold', 'ai')$q$; bad := bad || E'\n' || upper('another source') || ' WAS ALLOWED'; exception when others then if position('Unknown source' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another source') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  $q$select public.agent_comp_tenure('00000000-0000-4000-8000-00000000dead', 'Freehold')$q$; bad := bad || E'\n' || upper('no such comparable') || ' WAS ALLOWED'; exception when others then if position('isn''t there' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no such comparable') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── one not linked, and its address ──
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, compare_text, compare_ticked, private_note) values (aid2, 2, 'context', 'RB 3 Rbthree Street', 'Rbvale', 630000, 'This home is much like yours. RB words.', true, 'RB private') returning id into c3;
  j := public.agent_comp_tenure(c3, 'Cross-lease', 'linz', 'RB 3 Rbthree Street', 'Rbvale');
  update public.appraisal_comps set price = 631000, address = 'RB 3  Rbthree St' where id = c3;
  if coalesce(( (select tenure = 'Cross-lease' and price = 631000 from public.appraisal_comps where id = c3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same address written another way keeps it'); end if;
  update public.appraisal_comps set address = 'RB 33 Rbthree Street' where id = c3;
  if coalesce(( (select tenure is null and tenure_source is null from public.appraisal_comps where id = c3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another address lets go of what was read for the old one'); end if;
  j := public.agent_comp_tenure(c3, 'Leasehold'); update public.appraisal_comps set address = 'RB 3 Rbthree Street' where id = c3;
  if coalesce(( (select tenure = 'Leasehold' and tenure_source = 'tim' from public.appraisal_comps where id = c3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his own tap stays'); end if;
  update public.market_sales set tenure = 'Freehold', tenure_source = 'linz' where id = s2; update public.market_sales set price = 621000 where id = s2;
  if coalesce(( (select tenure = 'Freehold' from public.market_sales where id = s2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a sale keeps it when something else changes'); end if;
  update public.market_sales set address = 'RB 22 Rbtwo Street' where id = s2; if coalesce(( (select tenure is null and tenure_source is null from public.market_sales where id = s2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a sale whose address changed lets it go'); end if;

  -- ── a home for sale: kept with it, and followed when it sells ──
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method) values (aid2, 3, 'listed', 'RB 4 Rbfour Street', 'Rbvale', 700000, td - 20, 'Asking price') returning id, for_sale_id into c4, h1;
  j := public.agent_comp_tenure(c4, 'Freehold', 'linz', 'RB 4 Rbfour Street', 'Rbvale');
  if coalesce(( h1 is not null and (select tenure = 'Freehold' and tenure_source = 'linz' from public.for_sale_homes where id = h1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('kept with the home for sale'); end if;
  delete from public.appraisal_comps where appraisal_id = nid; j := public.agent_comp_from_for_sale(nid, array[h1]);
  if coalesce(( (select tenure = 'Freehold' and tenure_source = 'linz' from public.appraisal_comps where appraisal_id = nid and for_sale_id = h1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the next appraisal has it already (for sale)'); end if;
  insert into public.market_sales (address, suburb, sold_on, price, source) values ('RB 4 Rbfour Street', 'Rbvale', td, 705000, 'reinz');
  j := public.agent_comp_for_sale_swap(c4);
  if coalesce(( (select c.status = 'sold' and c.tenure = 'Freehold' and s.tenure = 'Freehold' and s.tenure_source = 'linz' from public.appraisal_comps c join public.market_sales s on s.id = c.sale_id where c.id = c4)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('shown as a recent sale: it stays, and the sale has it too'); end if;

  -- ── sealed: the word, never where it came from; look 15; the sellers' own from the page, one of the five words only ──
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on) values (aid2, 9, 'context', 'RB 5 Rbfive Street', 'Rbvale', 640000, td - 5) returning id into c5;
  j := public.appraisal_snapshot_build(aid2, '{"subject":{"bedrooms":3,"tenure":"Freehold"}}')->'content';
  if coalesce(( (j->>'look')::int = 15), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('look 15'); end if;
  select q into e from jsonb_array_elements(j->'comps') q where q->>'id' = c1::text;
  if coalesce(( e->>'tenure' = 'Unit title'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the comparable''s tenure is sealed'); end if;
  if coalesce(( (select not (q ? 'tenure') from jsonb_array_elements(j->'comps') q where q->>'id' = c5::text)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one not known has no key'); end if;
  if coalesce(( position('tenure_source' in j::text) = 0 and position('linz' in j::text) = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('where it came from is never sealed'); end if;
  if coalesce(( not exists (select 1 from jsonb_array_elements(j->'comps') q, jsonb_object_keys(q) k where k not in ('id', 'position', 'status', 'address', 'suburb', 'price', 'sold_on', 'listed_on', 'method', 'days_to_sell', 'days_on_market', 'days_at',
    'bedrooms', 'bathrooms', 'living_areas', 'floor_m2', 'land_m2', 'cv', 'tenure', 'agency', 'sold_by_tim', 'ad_text', 'compare_text', 'compare_ticked', 'compare_step', 'ring', 'distance_m', 'shown'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the sealed keys are as before plus tenure'); end if;
  if coalesce(( public.ap_subject('{"tenure":"Freehold","bedrooms":3}', false) = '{"tenure":"Freehold","bedrooms":3}' and public.ap_subject('{"tenure":"Life Estate","bedrooms":3,"tenure_source":"tim"}', false) = '{"bedrooms":3}'
    and public.ap_subject('{"tenure":1}', false) = '{}' and public.ap_subject('{"tenure":null,"cv":5,"parking":"Two"}', false) = '{"parking":"Two"}' and public.ap_subject('{"cv":5}', true) = '{"cv":5}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the sellers'' own: one of the five, nothing else'); end if;

  -- ── a sent copy ──
  if coalesce(( (select content::text = sent0::text and (content->>'look')::int = 14 from public.appraisal_snapshots where id = sid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the copy sent before is as it was sealed'); end if;
  begin execute  'select public.agent_comp_tenure(' || quote_literal(c0) || $q$, 'Freehold')$q$; bad := bad || E'\n' || upper('a tap on a sent one') || ' WAS ALLOWED'; exception when others then if position('has been sent' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a tap on a sent one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  $q$update public.appraisal_comps set tenure = 'Freehold', tenure_source = 'tim' where id = $q$ || quote_literal(c0); bad := bad || E'\n' || upper('a change under it') || ' WAS ALLOWED'; exception when others then if position('has been sent' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a change under it') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  j := public.agent_appraisal_send(aid2, array['rb-owner@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim', p_extras => '{"subject":{"bedrooms":3,"tenure":"Cross-lease"}}');
  if coalesce(( (select content->>'look' = '15' and content->'comps' @> '[{"tenure":"Unit title"}]' and content::text like '%"tenure": "Cross-lease"%' from public.appraisal_snapshots where id = (j->>'snapshot_id')::uuid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sent now: both sides are in the copy'); end if;
  j := public.agent_appraisal_new_version(aid2); nid := (j->>'appraisal_id')::uuid;
  if coalesce(( (select count(*) = 4 and count(*) filter (where o.tenure is not distinct from n.tenure and o.tenure_source is not distinct from n.tenure_source) = 4 from public.appraisal_comps n join public.appraisal_comps o on o.appraisal_id = aid2 and o.position = n.position where n.appraisal_id = nid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an updated version keeps each one and where it came from'); end if;
  select id into cl from public.appraisal_comps where appraisal_id = nid and position = 2; j := public.agent_comp_tenure(cl, 'Freehold');
  if coalesce(( (select tenure = 'Freehold' from public.appraisal_comps where id = cl) and (select tenure = 'Leasehold' from public.appraisal_comps where id = c3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and can be changed, the sent one can''t'); end if;
  raise exception 'ROLLBACK % checks as expected. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
