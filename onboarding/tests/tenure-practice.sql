-- Rollback test for migration 117 (tenure in the comparison). tests/tenure-rollback.js puts the whole migration inside the block, so one statement
-- applies it, runs the checks and then raises, which undoes it all: no column, no function, no row is kept. A line in CAPITALS means something was wrong.
-- Written to run on the local stand-in (tests/seal-build.sh) and, once Tim says "ready", as the practice run on live. It writes invented homes only
-- (every address is in a made-up Rbvale), prints true and false only, and sends no email (its test send only writes rows).
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; e jsonb; td date := (now() at time zone 'Pacific/Auckland')::date;
  pid uuid; aid uuid; aid2 uuid; nid uuid; sid uuid; s1 uuid; s2 uuid; h1 uuid; c1 uuid; c2 uuid; c3 uuid; c4 uuid; c5 uuid; c0 uuid; cl uuid; sent0 jsonb;
who text := (select u.id::text from auth.users u join public.agents a on lower(u.email) = lower(a.email) limit 1);
  agent text; b_views text; b_comps text; b_snaps text; b_sales text; b_homes text; b_funcs text; b_pol text; b_trg text; b_acl text;
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', coalesce(who, '00000000-0000-4000-8000-0000000000e4'), 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  -- a copy sent before 117 (look 14)
  insert into public.properties (address) values ('9 Rbhome Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB sent', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, '{"v":1}',
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on) values (aid, 1, 'sold', '12 Sample Street', 'Rbvale', 600000, td - 10) returning id into c0;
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

create function public.tenure_key(p_address text, p_suburb text) returns text language sql immutable set search_path = public as $$
  select case when (k ~ '^(lot ?[0-9]+[a-z]? )?(([0-9]+[a-z]?|[a-z])/)?[0-9]+[a-z]?(-[0-9]+[a-z]?)? [a-z]' or k ~ '^lot ?[0-9]+[a-z]? [a-z]')
      and tail !~ '\m(flat|unit|apartment|apt|penthouse|villa|townhouse|house|suite|studio|lot|level|floor|storey|story|ground|basement|loft|attic|annexe?|maisonette|dwelling|flat[a-z]|unit[a-z]|apartments|building|tower|wing|duplex|cottage|sleepout|boatshed|garage|gf|ph|block|rear|front|upstairs|downstairs)\M'
      and tail !~ '[0-9]' and tail !~ '\m(upper|lower|top|bottom|back|left|right|middle|side) *($|[-,)/])' and tail !~ '(^|[-,( /&])[a-z]($|[-,) /&])'
      and regexp_replace(replace(regexp_replace(coalesce(substring(tail from '[,(].*$'), ''), '\msaint\M', 'st', 'g'), regexp_replace(replace(lower(btrim(coalesce(p_suburb, ''))), '.', ''), '\msaint\M', 'st', 'g'), ''), '\m(dunedin|otago|city)\M|[^a-z0-9]', '', 'g') = '' then k end
    from (select public.sales_addr_key(p_address, p_suburb) k,
      case when a ~ '^((flat|unit|apartment|apt|lot) *)?([0-9a-z]+ *[,/]? *)?[0-9]+[a-z]?(-[0-9]+[a-z]?)? [^,(0-9]*\m(street|st|road|rd|avenue|ave|terrace|tce|place|pl|crescent|cres|drive|dr|lane|ln|way|court|ct|close|cl|grove|gr|parade|pde|esplanade|quay|rise|view|heights|square|sq|track|mews|row|walk|hill|loop|line|boulevard|blvd|highway|hwy|sh)\M' then regexp_replace(regexp_replace(a, '^.*?\m(street|st|road|rd|avenue|ave|terrace|tce|place|pl|crescent|cres|drive|dr|lane|ln|way|court|ct|close|cl|grove|gr|parade|pde|esplanade|quay|rise|view|heights|square|sq|track|mews|row|walk|hill|loop|line|boulevard|blvd|highway|hwy|sh)\M', ''), case when a ~ '^[^,(]*\m(highway|hwy|sh)\M' then '^ *[0-9]+[a-z]?\M' else '^$' end, '')
        else regexp_replace(a, '^((flat|unit|apartment|apt|lot) *)?([0-9a-z]+ *[,/]? *)?[0-9]+[a-z]?(-[0-9]+[a-z]?)? ', '') end tail
      from (select regexp_replace(regexp_replace(regexp_replace(lower(btrim(regexp_replace(regexp_replace(regexp_replace(translate(coalesce(p_address, ''), chr(160), ' '), '([A-Za-z]{2})\.(?=[A-Za-z])', '\1 ', 'g'), '\.(?![0-9])', '', 'g'), '\s+', ' ', 'g'))), '[, ]+(new zealand|nz)$', ''), '[, ]+9[0-9]{3}$', ''), ', *rd[. ]?[0-9]+\M', '', 'g') a) z) q $$;
create function public.tenure_same_home(p_addr1 text, p_sub1 text, p_addr2 text, p_sub2 text) returns boolean language sql immutable set search_path = public as $$
  select coalesce(k1 = k2, w1 = w2 and w1 <> ',')
    from (select public.tenure_key(p_addr1, p_sub1) k1, public.tenure_key(p_addr2, p_sub2) k2,
      lower(regexp_replace(btrim(coalesce(p_addr1, '')) || ',' || btrim(coalesce(p_sub1, '')), '\s+', ' ', 'g')) w1, lower(regexp_replace(btrim(coalesce(p_addr2, '')) || ',' || btrim(coalesce(p_sub2, '')), '\s+', ' ', 'g')) w2) q $$;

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

create function public.tenure_known(p_address text, p_suburb text, p_sale uuid, p_home uuid) returns table (tenure text, source text)
language sql stable security definer set search_path = public as $$
  with k as (select public.sales_addr_key(p_address, p_suburb) as key, (select h.sale_id from public.for_sale_homes h where h.id = p_home) as sold)
  select q.t, q.src from (
    select s.tenure t, s.tenure_source src, coalesce(s.id = p_sale or s.id = k.sold, false) linked, s.address, s.suburb, s.updated_at from k, public.market_sales s
      where s.id = p_sale or s.id = k.sold or s.addr_key = k.key
    union all
    select h.tenure, h.tenure_source, coalesce(h.id = p_home or h.sale_id = p_sale, false), h.address, h.suburb, h.updated_at from k, public.for_sale_homes h
      where h.id = p_home or h.sale_id = p_sale or h.addr_key = k.key) q
  where q.t is not null and ((q.linked and q.src = 'tim') or public.tenure_same_home(p_address, p_suburb, q.address, q.suburb))
  order by (q.src = 'tim') desc, q.linked desc, q.updated_at desc limit 1 $$;

create function public.tenure_give(p_address text, p_suburb text, p_sale uuid, p_home uuid, p_tenure text, p_source text, p_new boolean) returns void
language plpgsql security definer set search_path = public as $$
declare k text := public.sales_addr_key(p_address, p_suburb); sold uuid := (select h.sale_id from public.for_sale_homes h where h.id = p_home);
begin
  update public.market_sales s set tenure = p_tenure, tenure_source = p_source
    where (s.id = p_sale or s.id = sold or s.addr_key = k) and (s.tenure, s.tenure_source) is distinct from (p_tenure, p_source)
      and (((s.id = p_sale or s.id = sold) and p_source = 'tim') or public.tenure_same_home(p_address, p_suburb, s.address, s.suburb))
      and (s.tenure is null or (s.tenure_source = 'linz' and (p_source = 'tim' or p_new)) or (p_source = 'tim' and p_new));
  update public.for_sale_homes h set tenure = p_tenure, tenure_source = p_source
    where (h.id = p_home or h.sale_id = p_sale or h.addr_key = k) and (h.tenure, h.tenure_source) is distinct from (p_tenure, p_source)
      and (((h.id = p_home or h.sale_id = p_sale) and p_source = 'tim') or public.tenure_same_home(p_address, p_suburb, h.address, h.suburb))
      and (h.tenure is null or (h.tenure_source = 'linz' and (p_source = 'tim' or p_new)) or (p_source = 'tim' and p_new));
end $$;

create function public.appraisal_comp_tenure() returns trigger language plpgsql security definer set search_path = public as $$
declare was text; k record;
begin
  if exists (select 1 from public.appraisal_views v where v.id = new.appraisal_id and v.status = 'sent') then return new; end if;
  if tg_op = 'UPDATE' then
    was := old.tenure;
    if new.tenure_source = 'linz' and new.tenure is not distinct from old.tenure and (new.address, new.suburb) is distinct from (old.address, old.suburb)
       and not public.tenure_same_home(new.address, new.suburb, old.address, old.suburb) then
      new.tenure := null; new.tenure_source := null;
    end if;
  else was := new.tenure; end if;
  if tg_op = 'INSERT' or (new.sale_id, new.for_sale_id, new.address, new.suburb) is distinct from (old.sale_id, old.for_sale_id, old.address, old.suburb) then
    if new.tenure_source is distinct from 'tim' then
      select * into k from public.tenure_known(new.address, new.suburb, new.sale_id, new.for_sale_id);
      if k.tenure is not null and (new.tenure is null or k.source = 'tim') then new.tenure := k.tenure; new.tenure_source := k.source; end if;
    end if;
    if new.tenure is not null and (tg_op = 'INSERT' or (new.sale_id, new.for_sale_id) is distinct from (old.sale_id, old.for_sale_id)) then perform public.tenure_give(new.address, new.suburb, new.sale_id, new.for_sale_id, new.tenure, new.tenure_source, false); end if;
  end if;
  if new.compare_ticked and was is not null and new.tenure is distinct from was and new.compare_text ~* '(free ?hold|cross[- ]?lease|lease ?hold|unit title|company share|body corp|ground (rent|lease)|shared title|tenure)' then
    if tg_op = 'INSERT' then new.compare_ticked := false;
    elsif old.compare_ticked and new.compare_text is not distinct from old.compare_text then new.compare_ticked := false; end if;
  end if;
  return new;
end $$;
create trigger appraisal_comps_c_tenure before insert or update on public.appraisal_comps for each row execute function public.appraisal_comp_tenure();

create function public.agent_comp_tenure(p_comp uuid, p_tenure text, p_source text default 'tim', p_address text default null, p_suburb text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.appraisal_comps; kept boolean := false; others uuid[]; ticked uuid[];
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
    perform public.tenure_give(c.address, c.suburb, c.sale_id, c.for_sale_id, p_tenure, p_source, true);
    if p_source = 'tim' then
      select array_agg(o.id), array_agg(o.id) filter (where o.compare_ticked) into others, ticked from public.appraisal_comps o
        where o.id <> c.id and (o.tenure_source is distinct from 'tim' or o.tenure is not distinct from c.tenure)
          and (o.sale_id = c.sale_id or o.for_sale_id = c.for_sale_id or public.tenure_same_home(c.address, c.suburb, o.address, o.suburb))
          and not exists (select 1 from public.appraisal_views v where v.id = o.appraisal_id and v.status = 'sent');
      update public.appraisal_comps o set tenure = p_tenure, tenure_source = 'tim' where o.id = any(others);
    end if;
  end if;
  return (select jsonb_build_object('id', x.id, 'tenure', x.tenure, 'tenure_source', x.tenure_source, 'compare_ticked', x.compare_ticked, 'kept', kept,
      'unticked_on', coalesce((select jsonb_agg(distinct v.address) from public.appraisal_comps o join public.appraisal_views v on v.id = o.appraisal_id where o.id = any(ticked) and not o.compare_ticked and o.appraisal_id <> x.appraisal_id), '[]'))
    from public.appraisal_comps x where x.id = c.id);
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

revoke all on function public.tenure_key(text, text), public.tenure_same_home(text, text, text, text), public.tenure_address_moved(), public.appraisal_comp_tenure(),
  public.tenure_known(text, text, uuid, uuid), public.tenure_give(text, text, uuid, uuid, text, text, boolean) from public, anon, authenticated;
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
       and p.proname not in ('ap_subject', 'agent_appraisal_new_version', 'appraisal_snapshot_build', 'agent_comp_tenure', 'appraisal_comp_tenure', 'tenure_address_moved', 'tenure_same_home', 'tenure_known', 'tenure_give', 'tenure_key')) = b_funcs
    and (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q) = b_pol
    and (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal and tgname not in ('appraisal_comps_c_tenure', 'market_sales_tenure', 'for_sale_homes_s_tenure')) = b_trg), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no other function, policy or trigger changed'); end if;
  if coalesce(( has_function_privilege('authenticated', 'public.agent_comp_tenure(uuid,text,text,text,text)', 'execute') and not has_function_privilege('anon', 'public.agent_comp_tenure(uuid,text,text,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'public.appraisal_comp_tenure()', 'execute') and not has_function_privilege('authenticated', 'public.tenure_same_home(text,text,text,text)', 'execute') and not has_function_privilege('authenticated', 'public.tenure_address_moved()', 'execute')
    and not has_function_privilege('authenticated', 'public.tenure_known(text,text,uuid,uuid)', 'execute') and not has_function_privilege('authenticated', 'public.tenure_give(text,text,uuid,uuid,text,text,boolean)', 'execute') and not has_function_privilege('anon', 'public.tenure_give(text,text,uuid,uuid,text,text,boolean)', 'execute')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('who may call what'); end if;
  if coalesce(( (select string_agg(proname || coalesce(proacl::text, ''), ',' order by proname) from pg_proc where pronamespace = 'public'::regnamespace and proname in ('ap_subject', 'agent_appraisal_new_version', 'appraisal_snapshot_build')) = b_acl), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the three changed functions can be called by exactly who could before'); end if;

  -- ── the columns take one of the five words, with where it came from, or neither ──
  insert into public.market_sales (address, suburb, sold_on, price, source) values ('1 Rbone Street', 'Rbvale', td - 30, 610000, 'reinz') returning id into s1;
  insert into public.market_sales (address, suburb, sold_on, price, source) values ('2 Rbtwo Street', 'Rbvale', td - 40, 620000, 'reinz') returning id into s2;
  begin execute  $q$update public.market_sales set tenure = 'Fee simple', tenure_source = 'tim' where id = $q$ || quote_literal(s1); bad := bad || E'\n' || upper('a word that isn''t ours') || ' WAS ALLOWED'; exception when others then if position('market_sales_tenure_ok' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a word that isn''t ours') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  $q$update public.market_sales set tenure = 'Freehold' where id = $q$ || quote_literal(s1); bad := bad || E'\n' || upper('a tenure with no source') || ' WAS ALLOWED'; exception when others then if position('market_sales_tenure_ok' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a tenure with no source') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  $q$update public.market_sales set tenure = 'Freehold', tenure_source = 'relab' where id = $q$ || quote_literal(s1); bad := bad || E'\n' || upper('another source') || ' WAS ALLOWED'; exception when others then if position('market_sales_tenure_ok' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another source') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── only Tim ──
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB draft', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, '{"v":1}',
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid2;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB other', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, '{"v":1}', '{}', '[]') returning id into nid;
  perform set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000000000e5","email":"rb-owner@example.com","role":"authenticated","aal":"aal2"}', true);
  begin execute  'select public.agent_comp_tenure(' || quote_literal(c0) || $q$, 'Freehold')$q$; bad := bad || E'\n' || upper('a seller') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', '', true);
  begin execute  'select public.agent_comp_tenure(' || quote_literal(c0) || $q$, 'Freehold')$q$; bad := bad || E'\n' || upper('nobody signed in') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody signed in') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', agent, true);

  -- ── what the land records say is kept with the sale, for the next appraisal ──
  c1 := (public.agent_comp_from_sale(aid2, s1)->>'id')::uuid; c2 := (public.agent_comp_from_sale(nid, s1)->>'id')::uuid;
  if coalesce(( (select tenure is null and tenure_source is null from public.appraisal_comps where id = c1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a comparable from a sale with none starts empty'); end if;
  j := public.agent_comp_tenure(c1, 'Cross-lease', 'linz', '1 Rbone Street', 'Rbvale');
  if coalesce(( j->>'tenure' = 'Cross-lease' and j->>'tenure_source' = 'linz' and (j->>'kept')::boolean and (select tenure = 'Cross-lease' and tenure_source = 'linz' from public.market_sales where id = s1) and (select tenure is null from public.appraisal_comps where id = c2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('found: kept on the comparable and the sale'); end if;
  j := public.agent_comp_tenure(c2, 'Unit title', 'linz', '99 Rbelse Street', 'Rbvale');
  if coalesce(( not (j->>'kept')::boolean and j->>'tenure' is null and (select tenure = 'Cross-lease' from public.market_sales where id = s1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an answer for another address is left out'); end if;
  delete from public.appraisal_comps where id = c2; c2 := (public.agent_comp_from_sale(nid, s1)->>'id')::uuid;
  if coalesce(( (select tenure = 'Cross-lease' and tenure_source = 'linz' from public.appraisal_comps where id = c2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the next appraisal has it already'); end if;
  -- his tap: over the land records, on the sale, and on his other draft; never the other way round
  j := public.agent_comp_tenure(c1, 'Unit title');
  if coalesce(( j->>'tenure_source' = 'tim' and (select tenure = 'Unit title' and tenure_source = 'tim' from public.market_sales where id = s1) and (select tenure = 'Unit title' and tenure_source = 'tim' from public.appraisal_comps where id = c2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his tap goes to the sale and his other draft'); end if;
  j := public.agent_comp_tenure(c1, 'Freehold', 'linz', '1 Rbone Street', 'Rbvale');
  if coalesce(( not (j->>'kept')::boolean and j->>'tenure' = 'Unit title' and (select tenure = 'Unit title' and tenure_source = 'tim' from public.market_sales where id = s1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the land records never replace his tap'); end if;
  update public.appraisal_comps set tenure = null, tenure_source = null where id = c2; j := public.agent_comp_tenure(c2, 'Freehold', 'linz', '1 Rbone Street', 'Rbvale');
  if coalesce(( (select tenure = 'Unit title' from public.market_sales where id = s1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor on the sale'); end if;
  j := public.agent_comp_tenure(c2, 'Leasehold'); if coalesce(( (select tenure = 'Unit title' from public.appraisal_comps where id = c1) and (select tenure = 'Leasehold' from public.market_sales where id = s1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his tap on one draft leaves his own tap on another'); end if;
  begin execute  'select public.agent_comp_tenure(' || quote_literal(c1) || $q$, 'Unknown')$q$; bad := bad || E'\n' || upper('a word that isn''t ours') || ' WAS ALLOWED'; exception when others then if position('Pick a tenure' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a word that isn''t ours') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  'select public.agent_comp_tenure(' || quote_literal(c1) || $q$, null)$q$; bad := bad || E'\n' || upper('no word') || ' WAS ALLOWED'; exception when others then if position('Pick a tenure' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no word') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  'select public.agent_comp_tenure(' || quote_literal(c1) || $q$, 'Freehold', 'ai')$q$; bad := bad || E'\n' || upper('another source') || ' WAS ALLOWED'; exception when others then if position('Unknown source' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another source') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  $q$select public.agent_comp_tenure('00000000-0000-4000-8000-00000000dead', 'Freehold')$q$; bad := bad || E'\n' || upper('no such comparable') || ' WAS ALLOWED'; exception when others then if position('isn''t there' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no such comparable') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── one not linked, and its address ──
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, compare_text, compare_ticked, private_note) values (aid2, 2, 'context', '3 Rbthree Street', 'Rbvale', 630000, 'This home is much like yours. RB words.', true, 'RB private') returning id into c3;
  j := public.agent_comp_tenure(c3, 'Cross-lease', 'linz', '3 Rbthree Street', 'Rbvale');
  update public.appraisal_comps set price = 631000, address = '3  Rbthree St' where id = c3;
  if coalesce(( (select tenure = 'Cross-lease' and price = 631000 from public.appraisal_comps where id = c3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same address written another way keeps it'); end if;
  update public.appraisal_comps set address = '33 Rbthree Street' where id = c3;
  if coalesce(( (select tenure is null and tenure_source is null from public.appraisal_comps where id = c3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another address lets go of what was read for the old one'); end if;
  j := public.agent_comp_tenure(c3, 'Leasehold'); update public.appraisal_comps set address = '3 Rbthree Street' where id = c3;
  if coalesce(( (select tenure = 'Leasehold' and tenure_source = 'tim' from public.appraisal_comps where id = c3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his own tap stays'); end if;
  update public.market_sales set tenure = 'Freehold', tenure_source = 'linz' where id = s2; update public.market_sales set price = 621000 where id = s2;
  if coalesce(( (select tenure = 'Freehold' from public.market_sales where id = s2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a sale keeps it when something else changes'); end if;
  update public.market_sales set address = '22 Rbtwo Street' where id = s2; if coalesce(( (select tenure is null and tenure_source is null from public.market_sales where id = s2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a sale whose address changed lets it go'); end if;

  -- ── a home for sale: kept with it, and followed when it sells ──
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method) values (aid2, 3, 'listed', '4 Rbfour Street', 'Rbvale', 700000, td - 20, 'Asking price') returning id, for_sale_id into c4, h1;
  j := public.agent_comp_tenure(c4, 'Freehold', 'linz', '4 Rbfour Street', 'Rbvale');
  if coalesce(( h1 is not null and (select tenure = 'Freehold' and tenure_source = 'linz' from public.for_sale_homes where id = h1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('kept with the home for sale'); end if;
  delete from public.appraisal_comps where appraisal_id = nid; j := public.agent_comp_from_for_sale(nid, array[h1]);
  if coalesce(( (select tenure = 'Freehold' and tenure_source = 'linz' from public.appraisal_comps where appraisal_id = nid and for_sale_id = h1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the next appraisal has it already (for sale)'); end if;
  insert into public.market_sales (address, suburb, sold_on, price, source) values ('4 Rbfour Street', 'Rbvale', td, 705000, 'reinz');
  j := public.agent_comp_for_sale_swap(c4);
  if coalesce(( (select c.status = 'sold' and c.tenure = 'Freehold' and s.tenure = 'Freehold' and s.tenure_source = 'linz' from public.appraisal_comps c join public.market_sales s on s.id = c.sale_id where c.id = c4)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('shown as a recent sale: it stays, and the sale has it too'); end if;

  -- ── his word stays with the home: when it sells, on an updated version, on one never picked from the library, and at another sale of it ──
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method) values (nid, 20, 'listed', '6 Rbsix Street', 'Rbvale', 700000, td - 20, 'Asking price') returning id, for_sale_id into c4, h1;
  j := public.agent_comp_tenure(c4, 'Unit title');
  insert into public.market_sales (address, suburb, sold_on, price, source) values ('6 Rbsix Street', 'Rbvale', td, 705000, 'reinz') returning id into s2;
  if coalesce(( (select status = 'sold' and sale_id = s2 and tenure = 'Unit title' and tenure_source = 'tim' from public.for_sale_homes where id = h1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sold: the home is marked with its sale'); end if;
  c5 := (public.agent_comp_from_sale(aid2, s2)->>'id')::uuid;
  if coalesce(( (select tenure = 'Unit title' and tenure_source = 'tim' from public.appraisal_comps where id = c5) and (select tenure = 'Unit title' and tenure_source = 'tim' from public.market_sales where id = s2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and that sale, added to another appraisal, has his word'); end if;
  j := public.agent_comp_tenure(c5, 'Freehold', 'linz', '6 Rbsix Street', 'Rbvale'); if coalesce(( not (j->>'kept')::boolean and j->>'tenure' = 'Unit title'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('which the land records don''t replace'); end if;
  delete from public.appraisal_comps where id in (c4, c5);
  -- both sides have one: his wins, whichever side it is on
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method) values (nid, 21, 'listed', '7 Rbseven Street', 'Rbvale', 700000, td - 20, 'Asking price') returning id into c4;
  j := public.agent_comp_tenure(c4, 'Freehold', 'linz', '7 Rbseven Street', 'Rbvale');
  insert into public.market_sales (address, suburb, sold_on, price, source, tenure, tenure_source) values ('7 Rbseven Street', 'Rbvale', td, 705000, 'reinz', 'Cross-lease', 'tim') returning id into s2; j := public.agent_comp_for_sale_swap(c4);
  if coalesce(( (select sale_id = s2 and tenure = 'Cross-lease' and tenure_source = 'tim' from public.appraisal_comps where id = c4)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his on the sale: the comparable takes it'); end if;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method) values (nid, 22, 'listed', '8 Rbeight Street', 'Rbvale', 700000, td - 20, 'Asking price') returning id into c5;
  j := public.agent_comp_tenure(c5, 'Unit title');
  insert into public.market_sales (address, suburb, sold_on, price, source, tenure, tenure_source) values ('8 Rbeight Street', 'Rbvale', td, 705000, 'reinz', 'Freehold', 'linz') returning id into s2; j := public.agent_comp_for_sale_swap(c5);
  if coalesce(( (select c.sale_id = s2 and c.tenure = 'Unit title' and s.tenure = 'Unit title' and s.tenure_source = 'tim' from public.appraisal_comps c, public.market_sales s where c.id = c5 and s.id = s2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his on the comparable: the sale takes it'); end if;
  delete from public.appraisal_comps where id in (c4, c5);
  -- typed by hand, never linked: it is filed in the library, and his tap reaches it there; typed again, it has it already
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, source) values (nid, 23, 'sold', '10 Rbten Street', 'Rbvale', 640000, td - 6, 'tim') returning id into c4;
  j := public.agent_comp_tenure(c4, 'Leasehold'); if coalesce(( (select count(*) = 1 and bool_and(tenure = 'Leasehold' and tenure_source = 'tim') from public.market_sales where address = '10 Rbten Street') and (select sale_id is null from public.appraisal_comps where id = c4)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('typed by hand: the library''s sale has his tap'); end if;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, source) values (aid2, 24, 'context', '10 Rbten Street', 'Rbvale', 640000, td - 6, 'tim') returning id into c5; if coalesce(( (select tenure = 'Leasehold' and tenure_source = 'tim' from public.appraisal_comps where id = c5)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('typed again: it is there already'); end if;
  delete from public.appraisal_comps where id in (c4, c5);
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price) values (nid, 26, 'context', '16 Rbsixteen Street', 'Rbvale', 640000) returning id into c4;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price) values (aid2, 26, 'context', '16 Rbsixteen St', 'Rbvale', 640000) returning id into c5;
  j := public.agent_comp_tenure(c4, 'Cross-lease'); if coalesce(( (select tenure = 'Cross-lease' and tenure_source = 'tim' from public.appraisal_comps where id = c5)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('neither in a list: his tap still reaches his other draft'); end if;
  delete from public.appraisal_comps where id in (c4, c5);
  -- tapped wrong, then put right: his other draft follows, both times; one he tapped differently there stays
  c4 := (public.agent_comp_from_sale(aid2, s2)->>'id')::uuid; c5 := (public.agent_comp_from_sale(nid, s2)->>'id')::uuid;
  j := public.agent_comp_tenure(c4, 'Leasehold'); j := public.agent_comp_tenure(c4, 'Freehold');
  if coalesce(( (select tenure = 'Freehold' and tenure_source = 'tim' from public.appraisal_comps where id = c5) and (select tenure = 'Freehold' from public.market_sales where id = s2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('put right: the other draft follows'); end if;
  j := public.agent_comp_tenure(c5, 'Cross-lease'); j := public.agent_comp_tenure(c5, 'Unit title'); update public.appraisal_comps set tenure = 'Leasehold' where id = c4; j := public.agent_comp_tenure(c5, 'Freehold');
  if coalesce(( (select tenure = 'Leasehold' from public.appraisal_comps where id = c4)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a different answer tapped there stays'); end if; delete from public.appraisal_comps where id in (c4, c5);
  -- the same home on an appraisal already sent: the tap saves, and the sent one is left alone
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price) values (nid, 27, 'context', '12 Sample Street', 'Rbvale', 600000) returning id into c4;
  j := public.agent_comp_tenure(c4, 'Unit title'); if coalesce(( (j->>'kept')::boolean and (select tenure is null and tenure_source is null from public.appraisal_comps where id = c0)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same home on a sent appraisal is left alone'); end if; delete from public.appraisal_comps where id = c4;
  -- his word comes before the land records', wherever each is; and one sold under a slightly different address (matched by its listing) is still one home
  insert into public.market_sales (address, suburb, sold_on, price, source, tenure, tenure_source) values ('18 Rbeighteen Street', 'Rbvale', td - 400, 500000, 'reinz', 'Unit title', 'tim');
  insert into public.market_sales (address, suburb, sold_on, price, source, tenure, tenure_source) values ('18 Rbeighteen Street', 'Rbvale', td - 3, 640000, 'reinz', 'Freehold', 'linz') returning id into s2;
  c4 := (public.agent_comp_from_sale(nid, s2)->>'id')::uuid; if coalesce(( (select tenure = 'Unit title' and tenure_source = 'tim' from public.appraisal_comps where id = c4)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his word first, wherever it is'); end if; delete from public.appraisal_comps where id = c4;
  insert into public.for_sale_homes (address, suburb, status, method, price, listed_on, source, listing_id) values ('19 Rbnineteen Street', 'Rbvale', 'for_sale', 'Asking price', 700000, td - 20, 'tim', 'RBL-19') returning id into h1;
  insert into public.market_sales (address, suburb, sold_on, price, source, listing_id) values ('19A Rbnineteen Street', 'Rbvale', td, 705000, 'reinz', 'RBL-19') returning id into s2;
  if coalesce(( (select sale_id = s2 from public.for_sale_homes where id = h1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('set up: sold as another address'); end if;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, for_sale_id) values (nid, 28, 'context', '19 Rbnineteen Street', 'Rbvale', 700000, h1) returning id into c4;
  j := public.agent_comp_tenure(c4, 'Cross-lease'); if coalesce(( (select tenure = 'Cross-lease' and tenure_source = 'tim' from public.market_sales where id = s2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a tap reaches the sale it was sold as'); end if;
  delete from public.appraisal_comps where id = c4; update public.for_sale_homes set tenure = null, tenure_source = null where id = h1;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, for_sale_id) values (nid, 28, 'context', '19 Rbnineteen Street', 'Rbvale', 700000, h1) returning id into c4;
  if coalesce(( (select tenure = 'Cross-lease' and tenure_source = 'tim' from public.appraisal_comps where id = c4)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and is read back from it'); end if; delete from public.appraisal_comps where id = c4;
  -- an address put right keeps his tap on this comparable, and doesn't write it on the other address's sale
  insert into public.market_sales (address, suburb, sold_on, price, source, tenure, tenure_source) values ('41 Rbex Street', 'Rbvale', td - 3, 640000, 'reinz', 'Freehold', 'linz') returning id into s2;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price) values (nid, 29, 'context', '14 Rbex Street', 'Rbvale', 640000) returning id into c4; j := public.agent_comp_tenure(c4, 'Cross-lease');
  update public.appraisal_comps set address = '41 Rbex Street' where id = c4; if coalesce(( (select tenure = 'Cross-lease' from public.appraisal_comps where id = c4) and (select tenure = 'Freehold' and tenure_source = 'linz' from public.market_sales where id = s2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an address put right writes nothing on that home'); end if;
  delete from public.appraisal_comps where id = c4;
  if coalesce(( not exists (select 1 from (values ('Apartment 5, Level 2, 14 Rbex Street', 'Apartment 5, Level 2, 20 Rbother Road'), ('Unit 3, Rbcourt, 14 Rbex Street', 'Unit 3, Rbcourt, 20 Rbother Road'), ('Flat 2, Rear, 14 Rbex Street', 'Flat 2, Rear, 20 Rbother Road'),
      ('1st Floor, 14 Rbex Street', '1st Floor, 20 Rbother Road'), ('14 Rbex Street, Flat 2', '14 Rbex Street, Flat 3'), ('14 Rbex Street, Flat 2', '14 Rbex Street'), ('14 Rbex Street, 2', '14 Rbex Street'), ('14 Rbex Street', '16 Rbex Street'), ('14 Rbex Street Flat 2', '14 Rbex Street'), ('14 Rbex Street, Townhouse B', '14 Rbex St'), ('14 Rbex Street, Suite B', '14 Rbex St'), ('14 Rbex Street #2', '14 Rbex St'), ('Flat B, 14 Rbex Street', '14 Rbex Street'), ('14 Rbex Street, Upper', '14 Rbex Street, Lower'), ('14 Rbex Street, Upper', '14 Rbex St'), ('14 Rbex Street, B', '14 Rbex St'),
      ('14 Highgate Flat 2', '14 Highgate'), ('14 Highgate, Flat 2', '14 Highgate'), ('14 Highgate, Flat 2', '14 Highgate, Flat 3'), ('14 Rbex Rd 2', '14 Rbex Rd'), ('14 Rbex Rd 2', '14 Rbex Rd 3'),
      ('14 Highgate, Flat 2, Rb Hill', '14 Highgate, Flat 3, Rb Hill'), ('14 Highgate, Flat 2, Rb Hill', '14 Highgate, Rb Hill'), ('14 Highgate, Flat 2, Rb Hill', '14 Highgate'), ('14 Highgate Flat 2, Rb Hill', '14 Highgate, Rb Hill'), ('14 Highgate, Upper, Rb Hill', '14 Highgate, Rb Hill'), ('14 The Cove, Unit B, St Rbclair', '14 The Cove, St Rbclair'),
      ('14 Rbex Street, Penthouse', '14 Rbex Street'), ('14 Rbex Street, Basement', '14 Rbex Street'), ('14 Rbex Street, Duplex A', '14 Rbex Street, Duplex B'), ('14 Rbex Street, Tower B', '14 Rbex Street'), ('14 Rbex Street, 1002', '14 Rbex Street'), ('14 Rbex Street, Upper.', '14 Rbex Street'), ('14 Rbex Street, Flat.B', '14 Rbex Street'), ('14 Rbex Street, FlatB', '14 Rbex Street'), ('14 Rbex Street, Left', '14 Rbex Street, Right Hand Side'), ('14 Rbex Street, GF, Rbvale', '14 Rbex Street'), ('14 Rbex Street (Boatshed)', '14 Rbex Street'), ('14 Rbex Street, Flat.B', '14 Rbex Street, Flat.C'), ('14 Rbex Street, Rear.Upper', '14 Rbex Street'), ('14 Rbex Street, Ground', '14 Rbex Street'), ('14 Rbex Street, Second Dwelling', '14 Rbex Street'), ('14 Rbex Street, 1st Fl', '14 Rbex Street'), ('14 Rbex Street, B Rbvale', '14 Rbex Street'), ('14 Rbex Street,' || chr(160) || 'B', '14 Rbex Street')) q(a, b) where public.tenure_same_home(a, 'Rbvale', b, 'Rbvale'))
    and public.tenure_same_home('14 Rbex Street, Rbvale 9012', 'Rbvale', '14 Rbex St', 'Rbvale') and public.tenure_same_home('Lot 3, 14 Rbex Street', 'Rbvale', 'Lot 3 14 Rbex St', 'Rbvale') and public.tenure_same_home('Lot 3 Rbex Street', 'Rbvale', 'Lot 3 Rbex St', 'Rbvale')
    and public.tenure_same_home('14 Upper Rbex Street', 'Rbvale', '14 Upper Rbex St', 'Rbvale') and public.tenure_same_home('14 Rbex Road, RD 2, Rbvale 9076, New Zealand', 'Rbvale', '14 Rbex Rd', 'Rbvale') and public.tenure_same_home('B/14 Rbex Street', 'Rbvale', 'B/14 Rbex St', 'Rbvale')
    and public.tenure_same_home('14 Highgate, Rb Hill', 'Rb Hill', '14 Highgate', 'Rb Hill') and public.tenure_same_home('14 The Cove, St Rbclair, Dunedin 9012', 'Saint Rbclair', '14 The Cove', 'St Rbclair') and public.tenure_same_home('14 Rbex Rd., R.D. 2, Rbvale', 'Rbvale', '14 Rbex Road', 'Rbvale')
    and public.tenure_same_home('14 Highgate', 'Rbvale', '14 Highgate, Rbvale 9010, NZ', 'Rbvale') and public.tenure_same_home('2/14 Highgate', 'Rbvale', 'Flat 2, 14 Highgate', 'Rbvale') and public.tenure_same_home('14 State Highway 1', 'Rbvale', '14  State Highway 1, Rbvale', 'Rbvale') and public.tenure_same_home('2/14 Rbex Street', 'Rbvale', 'Unit 2, 14 Rbex Street, Rbvale', 'Rbvale') and not public.tenure_same_home('14 Rbex Street', 'Rbvale', '14 Rbex Street', 'Rbother')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a flat, level or number the key leaves out: never the same home'); end if;
  -- an address read without its number is only ever the same home word for word
  if coalesce(( not public.tenure_same_home('Villa 5, 14 Rbex Street', 'Rbvale', 'Villa 5, 20 Rbother Road', 'Rbvale') and public.tenure_same_home('Villa 5, 14 Rbex Street', 'Rbvale', 'villa 5,  14 Rbex Street', 'Rbvale')
    and public.tenure_same_home('Flat 2, 14 Rbex Street', 'Rbvale', '2/14 Rbex St', 'Rbvale') and not public.tenure_same_home('14 Rbex Street', 'Rbvale', '2/14 Rbex Street', 'Rbvale') and not public.tenure_same_home(null, null, null, null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('two villas with one number in two places are two homes'); end if;
  -- ticked wording that mentions how a home is owned is unticked when this home's changes; other wording, or the same tenure again, keeps its tick
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, tenure, tenure_source, compare_text, compare_ticked) values (nid, 25, 'context', '11 Rbten Street', 'Rbvale', 640000, td - 6, 'Cross-lease', 'linz', 'Much alike. Yours is also freehold, which buyers often prefer.', true) returning id into c4;
  if coalesce(( (select compare_ticked from public.appraisal_comps where id = c4)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('kept ticked to start with'); end if; j := public.agent_comp_tenure(c4, 'Cross-lease'); if coalesce(( (j->>'compare_ticked')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same again: still ticked'); end if;
  j := public.agent_comp_tenure(c4, 'Freehold'); if coalesce(( not (j->>'compare_ticked')::boolean and (select not compare_ticked and compare_text like 'Much alike.%' from public.appraisal_comps where id = c4)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changed: unticked, and the page is told'); end if;
  -- on his other draft: unticked there, and he is told which; the first answer for a home, and words ticked in the same save, never take a tick off
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, tenure, tenure_source, compare_text, compare_ticked) values (aid2, 25, 'context', '11 Rbten Street', 'Rbvale', 640000, 'Freehold', 'linz', 'Yours is also freehold, which buyers often prefer.', true) returning id into c5;
  if coalesce(( (select tenure = 'Freehold' and compare_ticked from public.appraisal_comps where id = c5)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his other draft starts ticked'); end if; j := public.agent_comp_tenure(c4, 'Unit title');
  if coalesce(( (select not compare_ticked and tenure = 'Unit title' from public.appraisal_comps where id = c5) and j->'unticked_on' = '["9 Rbhome Street, Rbvale"]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('unticked there, and he is told where'); end if;
  update public.appraisal_comps set tenure = 'Freehold', compare_text = 'Yours is on a cross-lease. RB words.', compare_ticked = true where id = c5; if coalesce(( (select compare_ticked from public.appraisal_comps where id = c5)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('ticked in the same save: his tick stands'); end if; delete from public.appraisal_comps where id = c5;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, compare_text, compare_ticked) values (aid2, 25, 'context', '21 Rbtwentyone Street', 'Rbvale', 640000, 'This home is a cross-lease and yours is freehold.', true) returning id into c5;
  j := public.agent_comp_tenure(c5, 'Cross-lease', 'linz', '21 Rbtwentyone Street', 'Rbvale'); if coalesce(( (j->>'compare_ticked')::boolean and j->>'tenure' = 'Cross-lease'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the first answer never unticks'); end if; delete from public.appraisal_comps where id = c5;
  -- its address put right lets the land records' tenure go: words that mention it come off with it, and stay off when the new answer comes
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, tenure, tenure_source, compare_text, compare_ticked) values (aid2, 25, 'context', '22 Rbtwentytwo Street', 'Rbvale', 640000, 'Freehold', 'linz', 'Both homes are freehold.', true) returning id into c5;
  update public.appraisal_comps set address = '24 Rbtwentytwo Street' where id = c5; if coalesce(( (select tenure is null and not compare_ticked from public.appraisal_comps where id = c5)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('let go: unticked'); end if;
  j := public.agent_comp_tenure(c5, 'Cross-lease', 'linz', '24 Rbtwentytwo Street', 'Rbvale'); if coalesce(( j->>'tenure' = 'Cross-lease' and not (j->>'compare_ticked')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and still off after the new answer'); end if; delete from public.appraisal_comps where id = c5;
  update public.appraisal_comps set compare_text = 'This home is much like yours. RB words.', compare_ticked = true where id = c4; j := public.agent_comp_tenure(c4, 'Cross-lease'); if coalesce(( (j->>'compare_ticked')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('other wording keeps its tick'); end if;
  delete from public.appraisal_comps where id = c4;

  -- ── sealed: the word, never where it came from; look 15; the sellers' own from the page, one of the five words only ──
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on) values (aid2, 9, 'context', '5 Rbfive Street', 'Rbvale', 640000, td - 5) returning id into c5;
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
  select n.id into cl from public.appraisal_comps n join public.appraisal_comps o on o.id = c1 and o.position = n.position where n.appraisal_id = nid; j := public.agent_comp_tenure(cl, 'Company share');
  if coalesce(( (select sale_id is null from public.appraisal_comps where id = cl) and (select tenure = 'Company share' and tenure_source = 'tim' from public.market_sales where id = s1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a tap on an updated version reaches the sale, though it isn''t linked'); end if;
  raise exception 'ROLLBACK % checks as expected. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
