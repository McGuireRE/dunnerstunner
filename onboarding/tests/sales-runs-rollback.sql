-- Rollback test for migration 062 (SL2, the Sales library update run). Run with onboarding/tests/sales-runs-rollback.js, which puts the whole
-- migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept.
-- Lower case reads as expected; CAPITALS mean something was wrong. Needs the stand-in chain to 055 (tests/sales-library-rollback.sql says
-- how the chain to 053 is built; then 054 and 055; local PostgreSQL only, never live). Invented data only (every address RB).
-- The close-off rule depends on today's date in New Zealand: after the 7th, last month closes off; on the 1st to the 7th it must not.
-- The test checks whichever applies today, and says which.
do $t$
declare out text := ''; x text; j jsonb; j2 jsonb; n int; r record; e text;
  td date := (now() at time zone 'Pacific/Auckland')::date; tm date; lm date; late boolean;
  agent text := '{"sub":"00000000-0000-4000-8000-0000000000e4","email":"rb-agent@example.com","role":"authenticated"}';
  vendor text := '{"sub":"00000000-0000-4000-8000-0000000000e1","email":"rb-owner@example.com","role":"authenticated"}';
  others_before text; guard_before text; early_before text; early_id uuid; gone_id uuid; cor_before text; notes_before text; rq uuid; run1 uuid; run2 uuid; run3 uuid; libL int; remL int; libT int;
begin
  tm := date_trunc('month', td)::date; lm := (tm - interval '1 month')::date; late := extract(day from td) > 7;
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent') on conflict do nothing;
  perform set_config('request.jwt.claims', agent, true);
  -- ── before 062, as on live: an earlier sale under a listing number (with Tim's correction and a note), and an earlier sale Tim removed ──
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', now() - interval '400 days', 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-LN-1', 'address', '7 Rbresale Street', 'suburb', 'Rbvale', 'sold_on', td - 400, 'price', 500000, 'bedrooms', 3, 'property_type', 'House'),
    jsonb_build_object('listing_id', 'RB-LN-3', 'address', '9 Rbgone Road', 'suburb', 'Rbvale', 'sold_on', td - 500, 'price', 410000, 'property_type', 'House'))));
  early_id := (j->'ids'->>0)::uuid; gone_id := (j->'ids'->>1)::uuid;
  perform public.agent_sale_correct(early_id, 'bedrooms', '4'::jsonb, 'RB: Tim counted four');
  perform public.agent_property_note_add(early_id, 'RB note: the earlier sale.', 'private');
  delete from public.market_sales where id = gone_id;
  select to_jsonb(s)::text into early_before from public.market_sales s where s.id = early_id;
  select string_agg(to_jsonb(c)::text, '|' order by id) into cor_before from public.sale_corrections c;
  select string_agg(to_jsonb(p)::text, '|' order by id) into notes_before from public.property_notes p;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('sales_file', 'agent_sales_import');
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  perform set_config('request.jwt.claims', '', true);

  $mig$__MIGRATION__$mig$;

  perform set_config('request.jwt.claims', agent, true);
  -- ── applying 062 changes nothing stored ──
  select to_jsonb(s)::text into x from public.market_sales s where s.id = early_id;
  if x is distinct from early_before then out := out || 'THE EARLIER SALE CHANGED ON APPLY; '; else out := out || 'applying it changes no stored sale; '; end if;
  if (select count(*) from public.sales_runs) = 0 then out := out || 'no run on record yet; '; else out := out || 'RUNS ON APPLY; '; end if;

  -- ── the importer fix ──
  -- a resale under the same listing number: ADDED, filed without the number, with a note; the earlier sale byte for byte untouched
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', now(), 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-LN-1', 'address', '7 Rbresale Street', 'suburb', 'Rbvale', 'sold_on', td - 5, 'price', 700000, 'bedrooms', 3, 'property_type', 'House'),
    jsonb_build_object('address', 'no price, so skipped'))));
  select to_jsonb(s)::text into x from public.market_sales s where s.id = early_id;
  if (j->>'added')::int = 1 and (j->>'updated')::int = 0 and x = early_before and (j->'ids'->>0)::uuid <> early_id
     and (select listing_id from public.market_sales where id = (j->'ids'->>0)::uuid) is null
     and j->'notes'->0->'notes' = '["that listing number is already on another sale, so it was left off this one"]'::jsonb then
    out := out || 'a resale under the same listing number is added, with a note, and the earlier sale is byte for byte untouched; ';
  else out := out || 'RESALE WRONG: ' || j::text || '; '; end if;
  if j->'outcomes' = jsonb_build_array(jsonb_build_object('n', 1, 'id', j->'ids'->0, 'added', true, 'changed', true), jsonb_build_object('n', 2, 'skipped', true))
     and j ? 'ids' and j ? 'comps_updated' and j ? 'skipped' and jsonb_array_length(j->'skipped') = 1 then
    out := out || 'each sale''s outcome in batch order, everything else as before; '; else out := out || 'OUTCOMES WRONG: ' || coalesce(j->>'outcomes', 'none') || '; '; end if;
  -- the earlier sale still shows Tim's 4 bedrooms; the resale (a later sale of the same home) takes his fact about the home
  if (select bedrooms from public.sales_library_read('tim', array[early_id])) = 4 then out := out || 'Tim''s correction still on the earlier sale; '; else out := out || 'CORRECTION LOST; '; end if;
  -- the same batch filed twice changes nothing the second time
  select string_agg(to_jsonb(s)::text, '|' order by id) into e from public.market_sales s;
  j2 := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', now(), 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-LN-1', 'address', '7 Rbresale Street', 'suburb', 'Rbvale', 'sold_on', td - 5, 'price', 700000, 'bedrooms', 3, 'property_type', 'House'))));
  select string_agg(to_jsonb(s)::text, '|' order by id) into x from public.market_sales s;
  if (j2->>'added')::int = 0 and (j2->>'updated')::int = 0 and (j2->>'unchanged')::int = 1 and x = e and (j2->'ids'->>0) = (j->'ids'->>0) then
    out := out || 'the same batch with the same gathered time again changes nothing; '; else out := out || 'SECOND FILING CHANGED SOMETHING: ' || j2::text || '; '; end if;
  -- a listing match within 7 days still updates the one sale
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', now(), 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-LN-2', 'address', '11 Rbsame Street', 'suburb', 'Rbhill', 'sold_on', td - 20, 'price', 600000))));
  j2 := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', now() + interval '1 minute', 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-LN-2', 'address', '11 Rbsame St, Rbhill', 'suburb', 'Rbhill', 'sold_on', td - 13, 'price', 610000))));
  if (j2->>'updated')::int = 1 and (j2->'ids'->>0) = (j->'ids'->>0) and (select count(*) from public.market_sales where listing_id = 'RB-LN-2' or address like '11 Rbsame%') = 1
     and (select price from public.market_sales where id = (j->'ids'->>0)::uuid) = 610000 and (select sold_on from public.market_sales where id = (j->'ids'->>0)::uuid) = td - 20 then
    out := out || 'a listing match 7 days apart still updates the one sale (its date kept); '; else out := out || 'LISTING MATCH WITHIN 7 DAYS WRONG: ' || j2::text || '; '; end if;
  j2 := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-LN-2', 'address', '11 Rbsame Street', 'suburb', 'Rbhill', 'sold_on', td - 12, 'price', 615000))));
  if (j2->>'added')::int = 1 and (j2->'notes'->0->'notes'->>0) like 'that listing number is already%' then out := out || '8 days apart: a separate sale; ';
  else out := out || '8 DAYS APART NOT SEPARATE: ' || j2::text || '; '; end if;
  -- REINZ moved the date 10 days, same price: still the one sale (its date kept); a different price 10 days apart is a new sale
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', now(), 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-LN-4', 'address', '13 Rbmove Street', 'suburb', 'Rbhill', 'sold_on', td - 40, 'price', 555000, 'bedrooms', 3))));
  j2 := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', now() + interval '1 minute', 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-LN-4', 'address', '13 Rbmove Street', 'suburb', 'Rbhill', 'sold_on', td - 30, 'price', 555000, 'bedrooms', 4))));
  if (j2->>'updated')::int = 1 and j2->'ids'->>0 = j->'ids'->>0 and (select count(*) from public.market_sales where address = '13 Rbmove Street') = 1
     and (select sold_on from public.market_sales where id = (j->'ids'->>0)::uuid) = td - 40 then
    out := out || 'same listing, same price, date moved 10 days: the one sale updated, its date kept; '; else out := out || 'SAME PRICE 10 DAYS WRONG: ' || j2::text || '; '; end if;
  j2 := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-LN-4', 'address', '13 Rbmove Street', 'suburb', 'Rbhill', 'sold_on', td - 30, 'price', 590000))));
  if (j2->>'added')::int = 1 and (select count(*) from public.market_sales where address = '13 Rbmove Street') = 2 then
    out := out || 'same listing, different price, 10 days apart: a new sale; '; else out := out || 'DIFFERENT PRICE 10 DAYS NOT NEW: ' || j2::text || '; '; end if;
  -- a removed earlier sale does not block the resale; the removed sale itself still stays out
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-LN-3', 'address', '9 Rbgone Road', 'suburb', 'Rbvale', 'sold_on', td - 3, 'price', 650000),
    jsonb_build_object('listing_id', 'RB-LN-3', 'address', '9 Rbgone Road', 'suburb', 'Rbvale', 'sold_on', td - 500, 'price', 410000))));
  if (j->>'added')::int = 1 and j->'skipped'->0->>'why' = 'You removed this sale, so it isn''t filed again' and (select listing_id from public.market_sales where id = (j->'ids'->>0)::uuid) = 'RB-LN-3' then
    out := out || 'a removed earlier sale does not block the resale (which takes the free listing number); the removed sale stays out; ';
  else out := out || 'REMOVED SALE BLOCKS OR CAME BACK: ' || j::text || '; '; end if;
  -- Tim's corrections and notes untouched
  if (select string_agg(to_jsonb(c)::text, '|' order by id) from public.sale_corrections c) is not distinct from cor_before
     and (select string_agg(to_jsonb(p)::text, '|' order by id) from public.property_notes p) is not distinct from notes_before then
    out := out || 'corrections and notes untouched; '; else out := out || 'CORRECTIONS OR NOTES CHANGED; '; end if;

  -- ── the run lifecycle ──
  perform set_config('request.jwt.claims', vendor, true);
  begin perform public.agent_sales_run_request(); out := out || 'A VENDOR ASKED FOR AN UPDATE; '; exception when others then out := out || 'a vendor is refused (' || sqlerrm || '); '; end;
  begin perform public.agent_sales_runs(); out := out || 'A VENDOR READ THE RUNS; '; exception when others then null; end;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_sales_runs();
  if j->'last' = 'null'::jsonb and j->'open' = 'null'::jsonb and j->'failed' = 'null'::jsonb and j->'closed' = '[]'::jsonb and j->'first_finished_at' = 'null'::jsonb then
    out := out || 'before any run: nothing to show; '; else out := out || 'EMPTY STATE WRONG: ' || j::text || '; '; end if;
  j := public.agent_sales_run_request(); rq := (j->>'id')::uuid;
  j2 := public.agent_sales_run_request();
  if j->>'status' = 'requested' and j->>'trigger' = 'request' and j->>'requested_by' = 'rb-agent@example.com' and j2->>'id' = rq::text then
    out := out || 'the button asks once (asking again returns the open request); '; else out := out || 'REQUEST WRONG: ' || j2::text || '; '; end if;
  j := public.agent_sales_run_start('saturday'); run1 := (j->>'id')::uuid;
  if run1 = rq and j->>'status' = 'running' and j->>'trigger' = 'request' and (j->>'from_month')::date = lm and (j->>'to_month')::date = tm and j->>'started_at' is not null then
    out := out || 'start takes up the request (last month and this one); '; else out := out || 'START WRONG: ' || j::text || '; '; end if;
  if (public.agent_sales_run_request()->>'id')::uuid = run1 then out := out || 'asking while it runs returns the running run; '; else out := out || 'REQUEST DURING RUN WRONG; '; end if;
  begin perform public.agent_sales_run_start('hand'); out := out || 'TWO RUNS AT ONCE; '; exception when others then out := out || 'a second start is refused (' || sqlerrm || '); '; end;
  begin perform public.agent_sales_run_cancel(run1); out := out || 'A RUNNING RUN WAS CANCELLED; '; exception when others then out := out || 'a running run can''t be cancelled; '; end;
  -- bad results are refused
  begin perform public.agent_sales_run_finish(run1, jsonb_build_object('added', 1.5, 'months', '[]'::jsonb)); out := out || 'A FRACTION WAS TAKEN; '; exception when others then null; end;
  begin perform public.agent_sales_run_finish(run1, jsonb_build_object('months', jsonb_build_array(jsonb_build_object('month', to_char(lm - 31, 'YYYY-MM'), 'reinz_total', 1)))); out := out || 'A MONTH OUTSIDE THE RUN WAS TAKEN; '; exception when others then null; end;
  begin perform public.agent_sales_run_finish(run1, jsonb_build_object('months', jsonb_build_array(jsonb_build_object('month', to_char(lm, 'YYYY-MM'), 'reinz_total', 2, 'left_out', 3)))); out := out || 'LEFT OUT OVER THE TOTAL WAS TAKEN; '; exception when others then null; end;
  begin perform public.agent_sales_run_finish(run1, jsonb_build_object('months', jsonb_build_array(jsonb_build_object('month', to_char(lm, 'YYYY-MM'))))); out := out || 'A MONTH WITH NO TOTAL WAS TAKEN; '; exception when others then null; end;
  out := out || 'bad results refused; ';
  -- last month: three REINZ sales filed, one of them removed by Tim; REINZ says 5, of which 2 farm sales were left out by rule
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-M-1', 'address', '1 Rbmonth Street', 'suburb', 'Rbvale', 'sold_on', lm + 2, 'price', 500000),
    jsonb_build_object('listing_id', 'RB-M-2', 'address', '2 Rbmonth Street', 'suburb', 'Rbvale', 'sold_on', lm + 3, 'price', 510000),
    jsonb_build_object('listing_id', 'RB-M-3', 'address', '3 Rbmonth Street', 'suburb', 'Rbvale', 'sold_on', lm + 4, 'price', 520000))));
  delete from public.market_sales where id = (j->'ids'->>2)::uuid;
  insert into public.market_sales (suburb, sold_on, price, address, source, from_comps, gathered_at) values ('Rbvale', lm + 5, 480000, '4 Rbmonth Street', 'relab', true, now() - interval '1 day');
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '4 Rbmonth Street', 'suburb', 'Rbvale', 'sold_on', lm + 5, 'price', 480000))));
  select * into r from public.market_sales where address = '4 Rbmonth Street';
  if (j->>'updated')::int = 1 and r.source = 'relab' and not r.from_comps and r.field_sources->'price'->>'source' = 'reinz' then
    out := out || 'a sale filed from a comparable, then confirmed by REINZ; '; else out := out || 'COMPARABLE THEN REINZ SEED WRONG; '; end if;
  select count(*) into libL from public.market_sales s where not s.from_comps and (s.source = 'reinz' or s.field_sources->'price'->>'source' = 'reinz') and s.sold_on >= lm and s.sold_on < tm;
  select count(*) into remL from public.sale_removals x where x.restored_at is null and x.sold_on >= lm and x.sold_on < tm;
  select count(*) into libT from public.market_sales s where not s.from_comps and (s.source = 'reinz' or s.field_sources->'price'->>'source' = 'reinz') and s.sold_on >= tm and s.sold_on < (tm + interval '1 month')::date;
  if libL - (select count(*) from public.market_sales s where s.source = 'reinz' and not s.from_comps and s.sold_on >= lm and s.sold_on < tm) = 1 then
    out := out || 'the count takes the comparable confirmed by REINZ; '; else out := out || 'COMPARABLE THEN REINZ NOT COUNTED; '; end if;
  if libL >= 3 and remL >= 1 then out := out || 'last month holds the three filed and the one removed; '; else out := out || 'MONTH SEED WRONG; '; end if;
  j := public.agent_sales_run_finish(run1, jsonb_build_object('added', 3, 'updated', 1, 'unchanged', 9, 'skipped', 0, 'photos', 12, 'months', jsonb_build_array(
    jsonb_build_object('month', to_char(lm, 'YYYY-MM'), 'reinz_total', libL + remL + 2, 'left_out', 2, 'left_out_why', '  2 farm   sales '),
    jsonb_build_object('month', to_char(tm, 'YYYY-MM'), 'reinz_total', libT + 7))));
  if j->>'status' = 'finished' and (j->>'added')::int = 3 and (j->>'photos')::int = 12 and j->'months'->0 = jsonb_build_object('month', to_char(lm, 'YYYY-MM'), 'reinz_total', libL + remL + 2, 'left_out', 2,
       'left_out_why', '2 farm sales', 'removed', remL, 'library_count', libL, 'agrees', true)
     and j->'months'->1 = jsonb_build_object('month', to_char(tm, 'YYYY-MM'), 'reinz_total', libT + 7, 'left_out', 0, 'left_out_why', '', 'removed', (select count(*) from public.sale_removals x where x.restored_at is null and x.sold_on >= tm), 'library_count', libT, 'agrees', false) then
    out := out || 'finish: the database counts the library and removals against REINZ (2 farm sales left out): agrees; this month (7 short) disagrees; ';
  else out := out || 'FINISH COUNTS WRONG: ' || j::text || '; '; end if;
  if late and (j->>'closed_month')::date = lm and j->>'closed_at' is not null then out := out || 'after the 7th: last month closed off; ';
  elsif not late and j->'closed_month' = 'null'::jsonb then out := out || 'on the 1st to the 7th: nothing closed off yet; ';
  else out := out || 'CLOSE-OFF WRONG (day ' || extract(day from td) || '): ' || coalesce(j->>'closed_month', 'none') || '; '; end if;
  begin perform public.agent_sales_run_finish(run1, '{"months":[]}'::jsonb); out := out || 'FINISHED TWICE; '; exception when others then out := out || 'a finished run can''t be finished again; '; end;
  -- (the whole test is one transaction with one now(); each run is moved back as if made minutes apart, as separate calls are)
  update public.sales_runs set requested_at = requested_at - interval '3 minutes', started_at = started_at - interval '3 minutes', finished_at = finished_at - interval '3 minutes',
    closed_at = closed_at - interval '3 minutes', created_at = created_at - interval '3 minutes' where id = run1;
  -- a second run re-reads the same months: never closes the same month twice
  j := public.agent_sales_run_start('hand'); run2 := (j->>'id')::uuid;
  j := public.agent_sales_run_finish(run2, jsonb_build_object('added', 0, 'months', jsonb_build_array(jsonb_build_object('month', to_char(lm, 'YYYY-MM'), 'reinz_total', libL + remL + 3, 'left_out', 2, 'left_out_why', '2 farm sales'))));
  if j->>'trigger' = 'hand' and j->'closed_month' = 'null'::jsonb and (j->'months'->0->>'agrees')::boolean = false then out := out || 'a second run doesn''t close the same month again; '; else out := out || 'SECOND RUN CLOSED AGAIN: ' || j::text || '; '; end if;
  update public.sales_runs set started_at = started_at - interval '2 minutes', finished_at = finished_at - interval '2 minutes', created_at = created_at - interval '2 minutes' where id = run2;
  j := public.agent_sales_runs();
  if (j->'last'->>'id')::uuid = run2 and j->'open' = 'null'::jsonb and j->'failed' = 'null'::jsonb and j->>'first_finished_at' is not null
     and ((late and jsonb_array_length(j->'closed') = 1 and j->'closed'->0 = jsonb_build_object('month', to_char(lm, 'YYYY-MM'), 'closed_at', j->'closed'->0->'closed_at', 'run', run1, 'seen', false,
            'library_count', libL, 'reinz_total', libL + remL + 2, 'left_out', 2, 'left_out_why', '2 farm sales', 'removed', remL, 'agrees', true))
          or (not late and j->'closed' = '[]'::jsonb)) then
    out := out || 'the page''s read: the last run, the closed-off month with its counts; '; else out := out || 'RUNS READ WRONG: ' || j::text || '; '; end if;
  -- fail, with the reason trimmed and capped
  j := public.agent_sales_run_start('saturday'); run3 := (j->>'id')::uuid;
  j := public.agent_sales_run_fail(run3, '   REINZ   asked to sign in again. ' || repeat('x', 600));
  if j->>'status' = 'failed' and left(j->>'error', 36) = 'REINZ asked to sign in again. xxxxxx' and length(j->>'error') = 500 and j->>'finished_at' is not null then
    out := out || 'fail: the reason kept, trimmed, at most 500 characters; '; else out := out || 'FAIL WRONG: ' || j::text || '; '; end if;
  j := public.agent_sales_runs();
  if (j->'failed'->>'id')::uuid = run3 and (j->'last'->>'id')::uuid = run2 then out := out || 'a failure newer than the last finished run shows; '; else out := out || 'FAILED NOT SHOWN; '; end if;
  update public.sales_runs set started_at = started_at - interval '1 minute', finished_at = finished_at - interval '1 minute', created_at = created_at - interval '1 minute' where id = run3;
  begin perform public.agent_sales_run_fail(run2, 'x'); out := out || 'A FINISHED RUN FAILED; '; exception when others then out := out || 'a finished run can''t be failed; '; end;
  -- seen
  j := public.agent_sales_run_seen(run3);
  if j->>'seen_at' is not null and j->>'seen_by' = 'rb-agent@example.com' then out := out || 'Done ticks it seen; '; else out := out || 'SEEN WRONG; '; end if;
  if late then j := public.agent_sales_run_seen(run1); if (public.agent_sales_runs()->'closed'->0->>'seen')::boolean then out := out || 'a closed-off month''s run ticked seen; '; else out := out || 'CLOSED SEEN WRONG; '; end if; end if;
  -- cancel: only a request
  j := public.agent_sales_run_request(); rq := (j->>'id')::uuid;
  j := public.agent_sales_run_cancel(rq);
  if j->>'status' = 'cancelled' and public.agent_sales_runs()->'open' = 'null'::jsonb then out := out || 'a request cancelled; '; else out := out || 'CANCEL WRONG; '; end if;
  begin perform public.agent_sales_run_cancel(rq); out := out || 'CANCELLED TWICE; '; exception when others then null; end;
  begin perform public.agent_sales_run_cancel(run2); out := out || 'A FINISHED RUN WAS CANCELLED; '; exception when others then out := out || 'nothing but a request can be cancelled; '; end;
  -- a finished run is newer than the failure: the failure no longer shows
  j := public.agent_sales_run_start('hand'); perform public.agent_sales_run_finish((j->>'id')::uuid, '{"months":[]}'::jsonb);
  if public.agent_sales_runs()->'failed' = 'null'::jsonb then out := out || 'a later finished run clears the failure; '; else out := out || 'OLD FAILURE STILL SHOWN; '; end if;
  -- a stale running run (over 3 hours) is marked failed when the next starts
  insert into public.sales_runs (trigger, status, started_at, from_month, to_month) values ('saturday', 'running', now() - interval '4 hours', lm, tm) returning id into run3;
  j := public.agent_sales_run_start('hand');
  select * into r from public.sales_runs where id = run3;
  if r.status = 'failed' and r.error like 'Did not finish%' and j->>'status' = 'running' and (j->>'id')::uuid <> run3 then out := out || 'a run left running over 3 hours is marked failed and the next starts; ';
  else out := out || 'STALE RUN WRONG: ' || r.status || '; '; end if;
  begin insert into public.sales_runs (trigger, status) values ('request', 'requested'); out := out || 'TWO OPEN AT ONCE; '; exception when unique_violation then out := out || 'one open at a time (index); '; end;
  perform public.agent_sales_run_fail((j->>'id')::uuid, '');
  if (select error from public.sales_runs where id = (j->>'id')::uuid) = 'No reason was given.' then out := out || 'a blank reason says so; '; else out := out || 'BLANK REASON WRONG; '; end if;
  -- the swept run's own finish is still taken (no newer run since, not ticked): finished, its error cleared
  -- (one transaction, one now(): every earlier run is moved 5 hours back, so none counts as started since)
  update public.sales_runs set started_at = started_at - interval '5 hours' where started_at is not null;
  j := public.agent_sales_run_start('hand'); update public.sales_runs set started_at = now() - interval '4 hours' where id = (j->>'id')::uuid;
  perform public.agent_sales_runs();
  select * into r from public.sales_runs where id = (j->>'id')::uuid;
  if r.status = 'failed' and r.swept then
    j2 := public.agent_sales_run_finish(r.id, '{"added":2,"months":[]}'::jsonb);
    if j2->>'status' = 'finished' and j2->>'error' = '' and (j2->>'added')::int = 2 then out := out || 'a swept run''s own finish is taken: finished, error cleared; '; else out := out || 'SWEPT FINISH WRONG: ' || j2::text || '; '; end if;
  else out := out || 'NOT SWEPT; '; end if;
  -- not once a newer run has started, nor once Tim ticked it
  j := public.agent_sales_run_start('hand'); update public.sales_runs set started_at = now() - interval '4 hours' where id = (j->>'id')::uuid;
  j2 := public.agent_sales_run_start('hand');
  begin perform public.agent_sales_run_finish((j->>'id')::uuid, '{"months":[]}'::jsonb); out := out || 'A SWEPT RUN FINISHED AFTER A NEWER START; '; exception when others then out := out || 'not after a newer run started; '; end;
  perform public.agent_sales_run_fail((j2->>'id')::uuid, 'x');
  update public.sales_runs set started_at = started_at - interval '5 hours' where started_at is not null;
  j := public.agent_sales_run_start('hand'); update public.sales_runs set started_at = now() - interval '4 hours' where id = (j->>'id')::uuid;
  perform public.agent_sales_runs(); perform public.agent_sales_run_seen((j->>'id')::uuid);
  begin perform public.agent_sales_run_finish((j->>'id')::uuid, '{"months":[]}'::jsonb); out := out || 'A TICKED SWEPT RUN FINISHED; '; exception when others then out := out || 'nor once ticked; '; end;
  -- a request never taken up is cancelled after 24 hours
  insert into public.sales_runs (trigger, status, requested_at, created_at) values ('request', 'requested', now() - interval '25 hours', now() - interval '25 hours') returning id into rq;
  j := public.agent_sales_runs();
  if (select status from public.sales_runs where id = rq) = 'cancelled' and j->'open' = 'null'::jsonb then out := out || 'a request not taken up in 24 hours is cancelled; '; else out := out || 'OLD REQUEST NOT CANCELLED; '; end if;
  -- Tim (authenticated) can read the table but write nothing straight to it
  if has_table_privilege('authenticated', 'public.sales_runs', 'select') and not has_table_privilege('authenticated', 'public.sales_runs', 'insert')
     and not has_table_privilege('authenticated', 'public.sales_runs', 'update') and not has_table_privilege('anon', 'public.sales_runs', 'select')
     and not has_function_privilege('anon', 'public.agent_sales_run_request()', 'execute') and has_function_privilege('authenticated', 'public.agent_sales_runs()', 'execute')
     and not has_function_privilege('authenticated', 'public.sales_runs_sweep()', 'execute') then
    out := out || 'grants: Tim reads, nobody writes directly, anon nothing; '; else out := out || 'GRANTS WRONG; '; end if;

  -- ── nothing else changed ──
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before then out := out || 'guard_signed_agreement unchanged; '; else out := out || 'THE SIGNED-AGREEMENT GUARD CHANGED; '; end if;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('sales_file', 'agent_sales_import') and p.proname not like '%sales_run%';
  if x = others_before then out := out || 'every other function unchanged; '; else out := out || 'ANOTHER FUNCTION CHANGED; '; end if;
  select to_jsonb(s)::text into x from public.market_sales s where s.id = early_id;
  if x = early_before then out := out || 'the earlier sale still byte for byte the same at the end; '; else out := out || 'THE EARLIER SALE CHANGED; '; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
