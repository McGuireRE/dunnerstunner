-- Local stand-in data for migration 064's rollback test (tests/market-spread-rollback.js). LOCAL PostgreSQL ONLY, NEVER the live project
-- (live has its own real months and sales; the rollback block reads whatever is there). Run once, committed, on the stand-in chain to 055
-- plus 062 (tests/sales-runs-rollback.sql says how it is built), before the block, so the block has something to check locally:
--   psql -v ON_ERROR_STOP=1 -f tests/market-spread-standin.sql
-- Invented data only (every address and name marked RB, the suburb Testville). Months are relative to today:
--   m0 (three months ago): 10 library homes (too few: no band)
--   m1 (two months ago):   40 homes; the stored month carries its own quartiles and bands (they win)
--   m2 (last month):       40 homes from $450,000 to $840,000, plus a section and a livestock farm (neither a home after 064)
-- and one month of another area ("RB Elsewhere"), and one draft appraisal with the market report on.
do $s$
declare m0 date := (date_trunc('month', now()) - interval '3 months')::date; m1 date := (date_trunc('month', now()) - interval '2 months')::date;
  m2 date := (date_trunc('month', now()) - interval '1 month')::date; i int;
begin
  insert into public.market_months (area, month, median, sales, days_to_sell, source, gathered_at) values ('Dunedin', m0, 600000, 100, 30, 'reinz', now());
  insert into public.market_months (area, month, median, lower_quartile, upper_quartile, sales, days_to_sell, bands, source, gathered_at)
    values ('Dunedin', m1, 600000, 500000, 700000, 60, 31, '[{"to":500000,"count":20},{"from":500000,"count":40}]'::jsonb, 'reinz', now());
  insert into public.market_months (area, month, median, sales, days_to_sell, source, gathered_at) values ('Dunedin', m2, 640000, 50, 32, 'reinz', now());
  insert into public.market_months (area, month, median, sales, source, gathered_at) values ('RB Elsewhere', m2, 500000, 40, 'other', now());
  for i in 1 .. 10 loop
    insert into public.market_sales (suburb, sold_on, price, address, property_type, source) values ('Testville', m0 + 3, 500000 + i * 10000, 'RB ' || i || ' Zero Street', 'House', 'reinz');
  end loop;
  for i in 1 .. 40 loop
    insert into public.market_sales (suburb, sold_on, price, address, property_type, source) values ('Testville', m1 + 5, 450000 + i * 10000, 'RB ' || i || ' One Street', 'House', 'reinz');
    insert into public.market_sales (suburb, sold_on, price, address, property_type, source) values ('Testville', m2 + 5, 440000 + i * 10000, 'RB ' || i || ' Two Street', 'House', 'reinz');
  end loop;
  insert into public.market_sales (suburb, sold_on, price, address, property_type, source) values ('Testville', m2 + 6, 250000, 'RB 1 Section Road', 'Section', 'reinz');
  insert into public.market_sales (suburb, sold_on, price, address, property_type, source) values ('Testville', m2 + 7, 3200000, 'RB 1 Farm Road', 'Livestock - Finishing', 'reinz');
  insert into public.appraisal_views (title, address, prepared_for, setup, sections, fields)
    values ('RB 5 Band Street, Testville: Market Appraisal', 'RB 5 Band Street, Testville', 'RB Person', '{"market":"true"}'::jsonb,
      '[{"type":"heading","text":"The market"},{"type":"market"}]'::jsonb, '{}'::jsonb);
end $s$;
