-- Rollback test for migration 040 (the past year's sales: homes only, and Tim's "Leave out of appraisals" switch). Run with
-- onboarding/tests/appraisal-suburb-homes-rollback.js, which puts the whole migration inside the block, so one statement applies it, runs
-- the checks and then raises, which undoes it all. Nothing is kept. The output is the exception message: lower case reads as expected;
-- a line in CAPITALS means something was wrong. Needs 033 to 039 and their stand-ins (tests/appraisal-send-standin.sql says how the
-- stand-in is built; then 037 and 039). Self-contained: it makes every row it needs (invented data only, every name and address marked
-- RB). The agent is the first row of public.agents, as in 032's to 039's tests.
do $t$
declare out text := ''; x text; j jsonb; jr jsonb; t0 timestamptz; ms1 numeric; ms2 numeric; ss jsonb; lv jsonb; r record; pid uuid; aid uuid; tok uuid; cnt int;
  others_before text; import_before text; build_before text; sales_before text; views_before text;
  td date := (now() at time zone 'Pacific/Auckland')::date;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  vendor text := json_build_object('email', 'rb-owner@example.com', 'sub', '33333333-3333-3333-3333-333333333333', 'role', 'authenticated')::text;
begin
  -- invented sales already stored before 040 (as on live): one a token sale, one a lifestyle block, one a section, one with no type
  insert into public.suburb_groups (name, suburbs, mode) values ('RB homes area', array['Rbvale', 'Rbhill'], 'one_suburb');
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, bathrooms, property_type, source, source_ref) values
    ('Rbvale', td - 10, 600000, 'RB-HOUSE-A, Rbvale', 3, 1, 'house', 'reinz', 'RB-H-1'),
    ('Rbhill', td - 20, 620000, 'RB-HOUSE-B, Rbhill', 3, 1, 'House', 'reinz', 'RB-H-2'),
    ('Rbvale', td - 30, 580000, 'RB-UNIT, Rbvale', 2, 1, ' Unit ', 'reinz', 'RB-H-3'),
    ('Rbvale', td - 40, 610000, 'RB-BLANK-TYPE, Rbvale', 3, 1, '', 'reinz', 'RB-H-4'),
    ('Rbvale', td - 50, 590000, 'RB-TOWNHOUSE, Rbvale', 3, 2, 'Townhouse', 'reinz', 'RB-H-5'),
    ('Rbvale', td - 15, 1450000, 'RB-LIFESTYLE, Rbvale', 4, 2, 'lifestyle', 'reinz', 'RB-H-6'),
    ('Rbhill', td - 25, 250000, 'RB-SECTION, Rbhill', null, null, 'Residential section', 'reinz', 'RB-H-7'),
    ('Rbvale', td - 35, 900000, 'RB-SHOP, Rbvale', null, null, 'Commercial', 'reinz', 'RB-H-8'),
    ('Rbvale', td - 5, 93000, 'RB-TOKEN, Rbvale', 3, 1, 'house', 'reinz', 'RB-H-9');
  select id into tok from public.market_sales where source_ref = 'RB-H-9';
  insert into public.properties (address) values ('RB 9 Home Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role, source) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner', 'agreement');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, setup, fields, sections) values
    (pid, 'RB homes', 'RB 9 Home Street, Rbvale', 'Robin', 'draft', '{"v":1,"suburb":"Rbvale"}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'appraisal_suburb_sales';
  select md5(pg_get_functiondef('public.agent_market_import(jsonb)'::regprocedure)) into import_before;
  select md5(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) into build_before;
  select string_agg(to_jsonb(s)::text, '|' order by id) into sales_before from public.market_sales s;
  select string_agg(to_jsonb(v)::text, '|' order by id) into views_before from public.appraisal_views v;
  -- before 040 every type counts (039)
  ss := public.appraisal_suburb_sales('Rbvale');
  if jsonb_array_length(ss->'rows') = 9 then out := out || 'before: 039 counts every type (9); '; else out := out || 'BEFORE WRONG: ' || jsonb_array_length(ss->'rows') || '; '; end if;

  alter table public.market_sales add column left_out boolean not null default false;
alter table public.market_sales add column left_out_by text check (length(left_out_by) <= 254);
alter table public.market_sales add column left_out_at timestamptz;

create function public.ap_is_home(t text) returns boolean language sql immutable set search_path = public as $$
  select lower(public.ap_suburb_name(t)) !~ '\m(lifestyle|sections?|land|farmland|farms?|farmlet|grazing|dairy|horticultur[a-z]*|forestry|orchards?|vineyards?|rural|commercial|industrial|retail|business|hospitality|carparks?|car ?parks?|vacant)\M'
     and lower(public.ap_suburb_name(t)) !~ '^offices?( (building|block|space|suite|premises))?$'
$$;
revoke all on function public.ap_is_home(text) from public, anon, authenticated;

create function public.appraisal_joined_suburbs(p_suburb text) returns text[]
language plpgsql stable set search_path = public as $$
declare sub text := public.ap_suburb_name(p_suburb); others text[];
begin
  if sub = '' then return '{}'; end if;
  select coalesce(array_agg(q.nm order by lower(q.nm) collate "C"), '{}') into others from (
    select distinct on (lower(public.ap_suburb_name(u.sb))) public.ap_suburb_name(u.sb) nm
      from public.suburb_groups g, unnest(g.suburbs) with ordinality as u(sb, ord)
     where g.mode = 'one_suburb' and exists (select 1 from unnest(g.suburbs) as w(sb) where lower(public.ap_suburb_name(w.sb)) = lower(sub))
       and public.ap_suburb_name(u.sb) <> '' and lower(public.ap_suburb_name(u.sb)) <> lower(sub)
     order by lower(public.ap_suburb_name(u.sb)), g.name collate "C", g.id, u.ord) q;
  return array[sub] || others;
end $$;
revoke all on function public.appraisal_joined_suburbs(text) from public, anon, authenticated;

create or replace function public.appraisal_suburb_sales(p_suburb text) returns jsonb
language plpgsql stable set search_path = public as $$
declare sub text := public.ap_suburb_name(p_suburb); td date := (now() at time zone 'Pacific/Auckland')::date; fd date; subs text[]; ssales jsonb;
begin
  if sub = '' then return null; end if;
  fd := (td - interval '12 months')::date;
  subs := public.appraisal_joined_suburbs(sub);
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('suburb', ms.suburb, 'sold_on', ms.sold_on, 'price', ms.price, 'address', ms.address, 'bedrooms', ms.bedrooms,
      'bathrooms', ms.bathrooms, 'floor_m2', ms.floor_m2, 'land_m2', ms.land_m2, 'days_to_sell', ms.days_to_sell, 'source', ms.source))
      order by ms.sold_on desc, ms.address collate "C", ms.price, ms.id), '[]'::jsonb)
    into ssales from public.market_sales ms
   where ms.sold_on >= fd and ms.sold_on <= td and lower(public.ap_suburb_name(ms.suburb)) = any (select lower(z.sb) from unnest(subs) as z(sb))
     and not ms.left_out and public.ap_is_home(ms.property_type);
  return jsonb_build_object('suburb', sub, 'suburbs', to_jsonb(subs),
    'area', case when cardinality(subs) < 2 then sub else array_to_string(subs[1:cardinality(subs) - 1], ', ') || ' and ' || subs[cardinality(subs)] end,
    'from', to_char(fd, 'YYYY-MM-DD'), 'to', to_char(td, 'YYYY-MM-DD'), 'rows', ssales);
end $$;
revoke all on function public.appraisal_suburb_sales(text) from public, anon, authenticated;

create function public.agent_market_sale_leave_out(p_id uuid, p_left_out boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.market_sales;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_left_out is null then raise exception 'Say whether to leave it out'; end if;
  update public.market_sales set left_out = p_left_out, left_out_by = left(coalesce(auth.jwt()->>'email', 'agent'), 254), left_out_at = now()
   where id = p_id returning * into r;
  if not found then raise exception 'That sale isn''t stored'; end if;
  return jsonb_build_object('id', r.id, 'left_out', r.left_out, 'left_out_by', r.left_out_by, 'left_out_at', r.left_out_at);
end $$;
revoke all on function public.agent_market_sale_leave_out(uuid, boolean) from public, anon;
grant execute on function public.agent_market_sale_leave_out(uuid, boolean) to authenticated;

create function public.agent_market_sales_review() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare td date := (now() at time zone 'Pacific/Auckland')::date; fd date; res jsonb; n bigint;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  fd := (td - interval '12 months')::date;
  select count(*) into n from public.market_sales;
  with s as (select ms.*, lower(public.ap_suburb_name(ms.suburb)) k, public.ap_is_home(ms.property_type) home
               from public.market_sales ms where ms.sold_on >= fd and ms.sold_on <= td),
  keys as (select s.k, min(public.ap_suburb_name(s.suburb)) nm from s group by s.k),
  ar as (select keys.k, j.subs, array(select lower(z.sb) from unnest(j.subs) as z(sb)) lk
           from keys cross join lateral (select public.appraisal_joined_suburbs(keys.nm) subs) j),
  med as materialized (select ar.k, (select percentile_cont(0.5) within group (order by h.price) from s h where h.home and not h.left_out and h.k = any (ar.lk)) med from ar),
  lo as (select distinct s.k, s.sold_on from s where s.left_out)
  select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'suburb', s.suburb, 'sold_on', s.sold_on, 'price', s.price, 'address', s.address,
      'property_type', s.property_type, 'source', s.source, 'home', s.home, 'left_out', s.left_out,
      'left_out_by', s.left_out_by, 'left_out_at', s.left_out_at,
      'area', case when cardinality(ar.subs) < 2 then ar.subs[1] else array_to_string(ar.subs[1:cardinality(ar.subs) - 1], ', ') || ' and ' || ar.subs[cardinality(ar.subs)] end,
      'median', round(med.med), 'low', coalesce(s.home and s.price < med.med / 2, false),
      'same_as_left_out', (s.source_ref is null and not s.left_out and exists (select 1 from lo where lo.k = s.k and lo.sold_on = s.sold_on)))
      order by s.sold_on desc, s.address collate "C", s.price, s.id), '[]'::jsonb) into res
    from s join ar on ar.k = s.k join med on med.k = s.k;
  return jsonb_build_object('stored', n, 'from', to_char(fd, 'YYYY-MM-DD'), 'to', to_char(td, 'YYYY-MM-DD'), 'sales', res);
end $$;
revoke all on function public.agent_market_sales_review() from public, anon;
grant execute on function public.agent_market_sales_review() to authenticated;

  -- ── nothing already there changed ──
  select string_agg((to_jsonb(s) - 'left_out' - 'left_out_by' - 'left_out_at')::text, '|' order by id) into x from public.market_sales s;
  if x is distinct from sales_before then out := out || 'A STORED SALE CHANGED; '; else out := out || 'stored sales unchanged; '; end if;
  select count(*) into cnt from public.market_sales where left_out or left_out_by is not null or left_out_at is not null;
  if cnt = 0 then out := out || 'every stored sale starts in (left_out false); '; else out := out || 'A SALE STARTED LEFT OUT; '; end if;
  select string_agg(to_jsonb(v)::text, '|' order by id) into x from public.appraisal_views v;
  if x is distinct from views_before then out := out || 'AN APPRAISAL CHANGED; '; else out := out || 'appraisals unchanged; '; end if;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'appraisal_suburb_sales'
     and p.proname not in ('ap_is_home', 'appraisal_joined_suburbs', 'agent_market_sale_leave_out', 'agent_market_sales_review');
  if x is distinct from others_before then out := out || 'ANOTHER FUNCTION CHANGED; '; else out := out || 'every other function unchanged (the import and the snapshot build included); '; end if;
  if md5(pg_get_functiondef('public.agent_market_import(jsonb)'::regprocedure)) <> import_before or md5(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> build_before then out := out || 'IMPORT OR BUILD CHANGED; '; end if;
  select string_agg(p.proname || '=' || coalesce(p.proacl::text, '') || '/' || p.prosecdef::text, ' ' order by p.proname) into x from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proname in ('ap_is_home', 'appraisal_joined_suburbs', 'appraisal_suburb_sales', 'agent_market_sale_leave_out', 'agent_market_sales_review');
  if x = 'agent_market_sale_leave_out={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}/true'
       || ' agent_market_sales_review={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}/true'
       || ' ap_is_home={postgres=X/postgres,service_role=X/postgres}/false'
       || ' appraisal_joined_suburbs={postgres=X/postgres,service_role=X/postgres}/false'
       || ' appraisal_suburb_sales={postgres=X/postgres,service_role=X/postgres}/false'
  then out := out || 'grants: Tim''s two functions for authenticated (security definer), the rest for nobody; '; else out := out || 'GRANTS WRONG: ' || coalesce(x, 'none') || '; '; end if;

  -- ── what counts as a home ──
  select string_agg(coalesce(t, 'null') || '=' || public.ap_is_home(t)::text, ',' order by i) into x
    from unnest(array[null, '', 'house', ' UNIT ', 'Townhouse', 'Apartment', 'flat', 'Residential dwelling', 'Home and income', 'Lifestyle', 'lifestyle dwelling', 'Residential section', 'Bare land', 'Rural', 'Farm', 'Commercial', 'INDUSTRIAL', 'Retail', 'Office', E'Section\t', 'Island house', 'farmland', 'Farm land', 'Carpark', 'carparks', 'Car park', 'Offices', 'Commercial office', 'Office building', 'Dwelling with home office', 'Mixed use', 'Retirement village unit']) with ordinality as u(t, i);
  if x = 'null=true,=true,house=true, UNIT =true,Townhouse=true,Apartment=true,flat=true,Residential dwelling=true,Home and income=true,Lifestyle=false,lifestyle dwelling=false,Residential section=false,Bare land=false,Rural=false,Farm=false,Commercial=false,INDUSTRIAL=false,Retail=false,Office=false,' || E'Section\t' || '=false,Island house=true,farmland=false,Farm land=false,Carpark=false,carparks=false,Car park=false,Offices=false,Commercial office=false,Office building=false,Dwelling with home office=true,Mixed use=true,Retirement village unit=true'
  then out := out || 'homes: house, unit, townhouse, apartment, flat and a blank type; not lifestyle, sections, land or farmland, rural, car parks, commercial, industrial, retail or an office (a home office is a home; mixed use and retirement units count for now); '; else out := out || 'HOME RULE WRONG: ' || x || '; '; end if;

  -- ── homes only, on the live read and the sealed value alike ──
  ss := public.appraisal_snapshot_build(aid, null)->'content'->'suburbSales';
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  lv := public.agent_appraisal_suburb_sales(aid);
  execute 'reset role';
  select string_agg(e->>'address', '|' order by i) into x from jsonb_array_elements(ss->'rows') with ordinality as q(e, i);
  if x = 'RB-TOKEN, Rbvale|RB-HOUSE-A, Rbvale|RB-HOUSE-B, Rbhill|RB-UNIT, Rbvale|RB-BLANK-TYPE, Rbvale|RB-TOWNHOUSE, Rbvale' and lv = ss
  then out := out || 'homes only (blank type kept; lifestyle, section and commercial out), the live read equal to the sealed value; '; else out := out || 'HOMES WRONG: ' || coalesce(x, 'none') || ' / same ' || (lv = ss)::text || '; '; end if;

  -- ── the review list: every stored sale, the token one flagged, nothing hidden ──
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  jr := public.agent_market_sales_review();
  execute 'reset role';
  j := jr->'sales';
  if (jr->>'stored')::bigint = (select count(*) from public.market_sales) and jr->>'from' = to_char((td - interval '12 months')::date, 'YYYY-MM-DD') and jr->>'to' = to_char(td, 'YYYY-MM-DD')
  then out := out || 'the list: the past 12 months, with the count of every sale stored; '; else out := out || 'LIST HEAD WRONG: ' || (jr - 'sales')::text || '; '; end if;
  select count(*) into cnt from jsonb_array_elements(j) e where (e->>'address') like 'RB-%';
  if cnt = 9 then out := out || 'the list: every stored sale, homes or not; '; else out := out || 'LIST COUNT WRONG: ' || cnt || '; '; end if;
  select string_agg(e->>'address', '|' order by e->>'address') into x from jsonb_array_elements(j) e where (e->>'low')::boolean and (e->>'address') like 'RB-%';
  if x = 'RB-TOKEN, Rbvale' then out := out || 'flagged: only the home under half the area''s median (a cheap section is not a home, so not flagged); '; else out := out || 'FLAG WRONG: ' || coalesce(x, 'none') || '; '; end if;
  select e into j from jsonb_array_elements(jr->'sales') e where e->>'address' = 'RB-TOKEN, Rbvale';
  if j->>'area' = 'Rbvale and Rbhill' and (j->>'median')::numeric = 595000 and (j->>'home')::boolean and not (j->>'left_out')::boolean
  then out := out || 'the token sale: its area, the median of its homes (595000), still counted until Tim says; '; else out := out || 'TOKEN ROW WRONG: ' || j::text || '; '; end if;

  -- ── Tim leaves it out: gone from the live read and the sealed value, still identical ──
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  j := public.agent_market_sale_leave_out(tok, true);
  lv := public.agent_appraisal_suburb_sales(aid);
  execute 'reset role';
  ss := public.appraisal_snapshot_build(aid, null)->'content'->'suburbSales';
  if (j->>'left_out')::boolean and j->>'left_out_by' = (select email from public.agents order by created_at limit 1) and j->>'left_out_at' is not null
     and position('RB-TOKEN' in ss::text) = 0 and jsonb_array_length(ss->'rows') = 5 and lv = ss
  then out := out || 'left out: recorded with who and when, gone from both, the live read equal to the sealed value; '; else out := out || 'LEAVE OUT WRONG: ' || j::text || '; '; end if;

  -- ── a newer pack keeps Tim's choice ──
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  j := public.agent_market_import(jsonb_build_object('format', 'mre.market/1', 'gathered_at', now(), 'months', '[]'::jsonb, 'sales', jsonb_build_array(
    jsonb_build_object('suburb', 'Rbvale', 'sold_on', td - 5, 'price', 93500, 'address', 'RB-TOKEN, Rbvale', 'ref', 'RB-H-9', 'property_type', 'house', 'bedrooms', 3))));
  execute 'reset role';
  select * into r from public.market_sales where id = tok;
  if (j->>'sales_updated')::int = 1 and r.price = 93500 and r.left_out then out := out || 're-import: the sale updated, still left out; '; else out := out || 'RE-IMPORT CLEARED IT: ' || j::text || ' ' || r.left_out::text || '; '; end if;
  -- a pack with no REINZ reference that corrects the left-out sale's price adds it again as a new row: it counts, but the list flags it
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  j := public.agent_market_import(jsonb_build_object('format', 'mre.market/1', 'gathered_at', now(), 'months', '[]'::jsonb, 'sales', jsonb_build_array(
    jsonb_build_object('suburb', ' rbvale', 'sold_on', td - 5, 'price', 93250, 'address', 'RB-TOKEN CORRECTED, Rbvale', 'property_type', 'house'))));
  jr := public.agent_market_sales_review();
  execute 'reset role';
  select string_agg(e->>'address', '|' order by e->>'address') into x from jsonb_array_elements(jr->'sales') e where (e->>'same_as_left_out')::boolean;
  if (j->>'sales_added')::int = 1 and x = 'RB-TOKEN CORRECTED, Rbvale' then out := out || 'a corrected copy with no reference: flagged as possibly the same sale (not hidden); ';
  else out := out || 'SAME-SALE FLAG WRONG: ' || coalesce(x, 'none') || '; '; end if;
  delete from public.market_sales where address = 'RB-TOKEN CORRECTED, Rbvale';
  -- and Tim can put it back
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  j := public.agent_market_sale_leave_out(tok, false);
  lv := public.agent_appraisal_suburb_sales(aid);
  execute 'reset role';
  ss := public.appraisal_snapshot_build(aid, null)->'content'->'suburbSales';
  if not (j->>'left_out')::boolean and jsonb_array_length(ss->'rows') = 6 and lv = ss then out := out || 'put back: counted again, both alike; '; else out := out || 'PUT BACK WRONG; '; end if;
  begin
    execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
    perform public.agent_market_sale_leave_out(gen_random_uuid(), true); out := out || 'AN UNKNOWN SALE WAS SET; ';
  exception when others then out := out || 'an unknown sale: refused (' || sqlerrm || '); '; end;
  execute 'reset role';

  -- ── a vendor and anon: refused ──
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', vendor, true);
  begin perform public.agent_market_sale_leave_out(tok, true); out := out || 'A VENDOR SET THE SWITCH; '; exception when others then out := out || 'vendor: switch refused (' || sqlerrm || '); '; end;
  begin perform public.agent_market_sales_review(); out := out || 'A VENDOR READ THE LIST; '; exception when others then out := out || 'vendor: list refused; '; end;
  begin update public.market_sales set left_out = true where id = tok; get diagnostics cnt = row_count; if cnt = 0 then out := out || 'vendor: no direct write; '; else out := out || 'A VENDOR WROTE A SALE; '; end if;
  exception when others then out := out || 'vendor: no direct write; '; end;
  execute 'reset role';
  execute 'set local role anon';
  begin perform public.agent_market_sale_leave_out(tok, true); out := out || 'ANON SET THE SWITCH; '; exception when insufficient_privilege then out := out || 'anon: switch refused; '; end;
  begin perform public.agent_market_sales_review(); out := out || 'ANON READ THE LIST; '; exception when insufficient_privilege then out := out || 'anon: list refused; '; end;
  execute 'reset role';
  if not (select left_out from public.market_sales where id = tok) then out := out || 'the switch as Tim left it; '; else out := out || 'THE SWITCH MOVED; '; end if;

  -- ── speed: 3,000 invented sales in 40 suburbs (two groups joined), well inside live's 8 s limit ──
  insert into public.suburb_groups (name, suburbs, mode) values ('RB speed A', array['Rbs1', 'Rbs2', 'Rbs3'], 'one_suburb'), ('RB speed B', array['Rbs10', 'Rbs11'], 'one_suburb');
  insert into public.market_sales (suburb, sold_on, price, address, property_type, source, source_ref)
    select 'Rbs' || (g % 40), td - (g % 360), 300000 + (g * 7919) % 900000, 'RB-SPEED ' || g, (array['house', 'unit', '', 'lifestyle', 'section'])[1 + g % 5], 'reinz', 'RB-SP-' || g
      from generate_series(1, 3000) g;
  update public.market_sales set left_out = true where source_ref like 'RB-SP-%' and right(source_ref, 2) = '07';
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  t0 := clock_timestamp(); jr := public.agent_market_sales_review(); ms1 := extract(epoch from clock_timestamp() - t0) * 1000;
  execute 'reset role';
  t0 := clock_timestamp(); j := public.appraisal_suburb_sales('Rbs1'); ms2 := extract(epoch from clock_timestamp() - t0) * 1000;
  select count(*) into cnt from jsonb_array_elements(jr->'sales') e where e->>'address' like 'RB-SPEED %';
  if cnt = 3000 and ms1 < 2000 and ms2 < 2000 and jsonb_array_length(j->'rows') > 0 then out := out || '3,000 sales: the list in ' || round(ms1) || ' ms, one area''s sales in ' || round(ms2) || ' ms; ';
  else out := out || 'TOO SLOW OR WRONG: ' || cnt || ' rows, ' || round(ms1) || ' ms, ' || round(ms2) || ' ms; '; end if;
  -- the median worked out once per area equals the median worked out sale by sale (as 040's first draft did)
  -- (checked on the first sale of each suburb: the check itself works sale by sale, so it is slow by design)
  select count(*) into cnt from (select distinct on (e->>'suburb') e from jsonb_array_elements(jr->'sales') e where e->>'address' like 'RB-SPEED %' order by e->>'suburb') q(e) where (e->>'median')::numeric is distinct from (
    select round(percentile_cont(0.5) within group (order by x.price)) from public.market_sales x where x.sold_on >= td - interval '12 months' and x.sold_on <= td and not x.left_out and public.ap_is_home(x.property_type)
      and lower(public.ap_suburb_name(x.suburb)) = any (select lower(z) from unnest(public.appraisal_joined_suburbs(e->>'suburb')) z));
  if cnt = 0 then out := out || 'each area''s median as worked out sale by sale; '; else out := out || 'MEDIANS DIFFER: ' || cnt || '; '; end if;

  -- ── the end: the live read equals the sealed value, through Send ──
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'RB homes', E'Hello Robin,\n\n[the appraisal link]\n\nTim');
  lv := public.agent_appraisal_suburb_sales(aid);
  execute 'reset role';
  select content->'suburbSales' into ss from public.appraisal_snapshots where id = (j->>'snapshot_id')::uuid;
  if ss = lv then out := out || 'sent: the sealed copy holds exactly the live read; '; else out := out || 'SEALED COPY DIFFERS FROM THE LIVE READ; '; end if;

  raise exception 'ROLLBACK %', out;
end $t$;
