-- Rollback test for migration 064 (the market band). Run with onboarding/tests/market-spread-rollback.js, which puts the whole migration
-- inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept: no function, no
-- grant, no row. Lower case reads as expected; CAPITALS mean something was wrong.
-- Written to run as the practice run on LIVE (whoever runs it there, not the builder) as well as on the local stand-in chain to 055 plus
-- 062 with tests/market-spread-standin.sql loaded first (local only). It reads whatever months and sales are there, and makes only
-- invented rows of its own inside the block (the suburb Testville, every address marked RB), all undone by the final raise.
-- It prints counts and true/false only: never an address, a name, a price or a figure from a real month or sale.
do $t$
declare out text := ''; j jsonb; rm jsonb; e jsonb; s jsonb; o jsonb; x text; n int; n2 int; k int; ok boolean; ok2 boolean; newest date; aid uuid;
  h0 int; h1 int; b0 int; b1 int; sid uuid; fid uuid; xid uuid; st record; ob jsonb;
  agent text := '{"sub":"00000000-0000-4000-8000-0000000000e4","email":"rb-agent@example.com","role":"authenticated"}';
  vendor text := '{"sub":"00000000-0000-4000-8000-0000000000e1","email":"rb-owner@example.com","role":"authenticated"}';
  old_months jsonb; guard_before text; others_before text; months_before text; sales_before text; build_grants text;
begin
  -- ── before 064: what the old sealing statement built for every Dunedin month; every other function; the stored months and sales ──
  select coalesce(jsonb_object_agg(mm.month::text, jsonb_strip_nulls(jsonb_build_object('area', mm.area, 'month', mm.month, 'median', mm.median, 'lower_quartile', mm.lower_quartile,
      'upper_quartile', mm.upper_quartile, 'sales', mm.sales, 'days_to_sell', mm.days_to_sell, 'bands', mm.bands, 'source', mm.source, 'gathered_at', mm.gathered_at))), '{}'::jsonb)
    into old_months from public.market_months mm where mm.area = 'Dunedin';
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('ap_is_home', 'appraisal_snapshot_build');
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into months_before from public.market_months q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into sales_before from public.market_sales q;
  select string_agg(r.grantee, ',' order by r.grantee) into build_grants from information_schema.routine_privileges r where r.routine_schema = 'public' and r.routine_name = 'appraisal_snapshot_build';

  $mig$__MIGRATION__$mig$;

  -- ── applying 064 changes nothing stored and no other function ──
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.market_months q;
  out := out || case when x = months_before then 'no stored month changed; ' else 'A STORED MONTH CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.market_sales q;
  out := out || case when x = sales_before then 'no stored sale changed; ' else 'A STORED SALE CHANGED; ' end;
  out := out || case when md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before then 'signing guard unchanged; ' else 'THE SIGNING GUARD CHANGED; ' end;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('ap_is_home', 'appraisal_snapshot_build', 'market_spread', 'market_report_months', 'agent_market_report_months');
  out := out || case when x = others_before then 'no other function changed; ' else 'ANOTHER FUNCTION CHANGED; ' end;
  select string_agg(r.grantee, ',' order by r.grantee) into x from information_schema.routine_privileges r where r.routine_schema = 'public' and r.routine_name = 'appraisal_snapshot_build';
  out := out || case when x is not distinct from build_grants then 'snapshot build grants unchanged; ' else 'SNAPSHOT BUILD GRANTS CHANGED; ' end;
  ok := not has_function_privilege('anon', 'public.market_spread(text)', 'execute') and not has_function_privilege('authenticated', 'public.market_spread(text)', 'execute')
    and not has_function_privilege('anon', 'public.market_report_months(text)', 'execute') and not has_function_privilege('authenticated', 'public.market_report_months(text)', 'execute')
    and not has_function_privilege('anon', 'public.agent_market_report_months()', 'execute') and has_function_privilege('authenticated', 'public.agent_market_report_months()', 'execute')
    and not has_function_privilege('authenticated', 'public.appraisal_snapshot_build(uuid,jsonb)', 'execute');
  out := out || 'grants as meant: ' || ok || '; ';
  out := out || 'livestock not a home: ' || (not public.ap_is_home('Livestock - Finishing') and not public.ap_is_home('Livestock')) || ', house still a home: ' || public.ap_is_home('House')
    || ', blank still a home: ' || public.ap_is_home('') || ', livestock kind other: ' || (public.sales_kind('Livestock') = 'other') || '; ';

  -- ── (a) market_spread('Dunedin'): every month has 7 bands in price order summing to its homes, at least 30 homes, lq <= stored median <= uq ──
  j := public.market_spread('Dunedin');
  n := jsonb_array_length(j); ok := true;
  for e in select q from jsonb_array_elements(j) q loop
    select * into st from public.market_months m where m.area = 'Dunedin' and m.month = (e->>'month')::date;
    if not found or jsonb_array_length(e->'bands') <> 7 or (e->>'homes')::int < 30
       or (select sum((b->>'count')::int) from jsonb_array_elements(e->'bands') b) <> (e->>'homes')::int
       or (e->>'lower_quartile')::int >= (e->>'upper_quartile')::int
       or (st.median is not null and not ((e->>'lower_quartile')::int <= st.median and st.median <= (e->>'upper_quartile')::int))
       or (st.sales is not null and (e->>'homes')::int * 2 < st.sales)
       or e->'bands'->0 ? 'from' or not (e->'bands'->0 ? 'to') or e->'bands'->6 ? 'to' or not (e->'bands'->6 ? 'from')
       or (select count(*) from jsonb_array_elements(e->'bands') b where b ? 'from' and b ? 'to') <> 5
       or (e->'bands'->0->>'to')::int <> 400000 or (e->'bands'->6->>'from')::int <> 1000000 then ok := false; end if;
  end loop;
  out := out || '(a) market_spread(Dunedin): ' || n || ' months, each with 7 bands summing to its homes and the median inside its middle half: ' || ok || '; ';
  select count(*) into k from public.market_months m where m.area = 'Dunedin' and not exists (select 1 from jsonb_array_elements(j) q where (q->>'month')::date = m.month);
  out := out || 'Dunedin months skipped: ' || k || '; ';
  -- ── (b) another area is empty, without reading the library ──
  out := out || '(b) market_spread(Somewhere else) empty: ' || (public.market_spread('Somewhere else') = '[]'::jsonb) || ', null empty: ' || (public.market_spread(null) = '[]'::jsonb) || '; ';

  -- ── (c) market_report_months('Dunedin'): one object per stored month; a skipped month exactly as the old statement built it; stored figures win ──
  rm := public.market_report_months('Dunedin');
  select count(*) into k from public.market_months m where m.area = 'Dunedin';
  out := out || '(c) report months ' || jsonb_array_length(rm) || ' of ' || k || ' stored: ' || (jsonb_array_length(rm) = k) || '; ';
  ok := true; ok2 := true; n := 0; n2 := 0;
  for o in select q from jsonb_array_elements(rm) q loop
    select q into s from jsonb_array_elements(j) q where q->>'month' = o->>'month';
    ob := old_months->(o->>'month');
    if o ? 'homes' then ok := false; end if;
    if s is null then
      if o is distinct from ob then ok := false; end if;
      n := n + 1;
    else
      -- everything but the quartiles and bands is exactly as before
      if (o - 'lower_quartile' - 'upper_quartile' - 'bands' - 'spread_from' - 'bands_from') is distinct from (ob - 'lower_quartile' - 'upper_quartile' - 'bands') then ok2 := false; end if;
      if ob ? 'lower_quartile' and ob ? 'upper_quartile' then
        if o ? 'spread_from' or o->'lower_quartile' is distinct from ob->'lower_quartile' then ok2 := false; end if;
      elsif o->>'spread_from' is distinct from 'library' or o->'lower_quartile' is distinct from s->'lower_quartile' or o->'upper_quartile' is distinct from s->'upper_quartile' then ok2 := false;
      end if;
      if jsonb_array_length(coalesce(ob->'bands', '[]'::jsonb)) > 0 then
        if o ? 'bands_from' or o->'bands' is distinct from ob->'bands' then ok2 := false; end if;
      elsif o->>'bands_from' is distinct from 'library' or o->'bands' is distinct from s->'bands' then ok2 := false;
      end if;
      n2 := n2 + 1;
    end if;
    s := null;
  end loop;
  out := out || n || ' months without library figures exactly as before: ' || ok || '; ' || n2 || ' months with them, marked, stored figures kept: ' || ok2 || '; ';

  -- ── (d) a made-up home in the newest month counts once; left out, it doesn't; a livestock farm and a section never count ──
  newest := (select max((q->>'month')::date) from jsonb_array_elements(j) q);
  if newest is null then
    out := out || '(d) no month from the library to test; ';
  else
    select (q->>'homes')::int, (q->'bands'->6->>'count')::int into h0, b0 from jsonb_array_elements(j) q where (q->>'month')::date = newest;
    insert into public.market_sales (suburb, sold_on, price, address, property_type, source) values ('Testville', newest + 9, 9900000, 'RB 1 Bandtest Street', 'House', 'reinz') returning id into sid;
    select (q->>'homes')::int, (q->'bands'->6->>'count')::int into h1, b1 from jsonb_array_elements(public.market_spread('Dunedin')) q where (q->>'month')::date = newest;
    out := out || '(d) a made-up home adds one: ' || (h1 = h0 + 1 and b1 = b0 + 1) || '; ';
    update public.market_sales set left_out = true where id = sid;
    select (q->>'homes')::int into h1 from jsonb_array_elements(public.market_spread('Dunedin')) q where (q->>'month')::date = newest;
    out := out || 'left out, it is gone again: ' || (h1 = h0) || '; ';
    insert into public.market_sales (suburb, sold_on, price, address, property_type, source) values ('Testville', newest + 9, 9800000, 'RB 2 Bandtest Farm', 'Livestock - Finishing', 'reinz') returning id into fid;
    insert into public.market_sales (suburb, sold_on, price, address, property_type, source) values ('Testville', newest + 9, 9700000, 'RB 3 Bandtest Section', 'Section', 'reinz') returning id into xid;
    select (q->>'homes')::int into h1 from jsonb_array_elements(public.market_spread('Dunedin')) q where (q->>'month')::date = newest;
    out := out || 'a livestock farm and a section are not counted: ' || (h1 = h0) || '; ';
    -- the report and the sealing follow the same sales
    update public.market_sales set left_out = false where id = sid;
    select (q->'bands'->6->>'count')::int into b1 from jsonb_array_elements(public.market_report_months('Dunedin')) q where (q->>'month')::date = newest and q->>'bands_from' = 'library';
    out := out || 'the report reader follows: ' || coalesce((b1 = b0 + 1)::text, 'no library bands on that month') || '; ';
  end if;

  -- ── (e) Tim's page reader: agents only ──
  perform set_config('request.jwt.claims', vendor, true);
  begin
    perform public.agent_market_report_months();
    out := out || '(e) A NON-AGENT READ THE MONTHS; ';
  exception when others then
    out := out || '(e) non-agent refused with Agent only: ' || (sqlerrm = 'Agent only') || '; ';
  end;
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent') on conflict do nothing;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_market_report_months();
  out := out || 'agent reads every stored month: ' || (jsonb_array_length(j) = (select count(*) from public.market_months)) || '; ';
  perform set_config('request.jwt.claims', '', true);

  -- ── (f) the newest draft appraisal with the market report on: sealed months come through the reader (counts only) ──
  select v.id into aid from public.appraisal_views v where v.status is distinct from 'sent' and v.setup->>'market' = 'true' order by v.updated_at desc, v.id limit 1;
  if aid is null then
    out := out || '(f) no draft appraisal with the market report on; ';
  else
    begin
      j := public.appraisal_snapshot_build(aid, null);
      n := jsonb_array_length(coalesce(j->'content'->'months', '[]'::jsonb));
      select count(*) into k from jsonb_array_elements(coalesce(j->'content'->'months', '[]'::jsonb)) q where q->>'spread_from' = 'library';
      select count(*) into n2 from jsonb_array_elements(coalesce(j->'content'->'months', '[]'::jsonb)) q where q->>'bands_from' = 'library';
      out := out || '(f) draft sealed with ' || n || ' months, ' || k || ' carrying spread_from, ' || n2 || ' carrying bands_from; ';
    exception when others then
      out := out || '(f) THE DRAFT COULD NOT BE BUILT (' || left(sqlstate, 5) || '); ';
    end;
  end if;

  raise exception 'ROLLBACK %', out;
end $t$;
