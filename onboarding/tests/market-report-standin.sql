-- What the local copy (dj_tpl of data-care-build.sh, with 110 and 064 on top) lacks for market-report-rollback.js: the monthly REINZ figures' table,
-- as 034 makes it. Local PostgreSQL only, never live. Made-up figures.
create table if not exists public.market_months (area text not null, month date not null, median integer, lower_quartile integer, upper_quartile integer, sales integer,
  days_to_sell integer, bands jsonb not null default '[]'::jsonb, source text not null default 'reinz', gathered_at timestamptz not null default now(), primary key (area, month));
insert into public.market_months (area, month, median, sales, days_to_sell)
  select 'Dunedin', (date_trunc('month', now() at time zone 'Pacific/Auckland') - make_interval(months => g))::date, 600000 + g * 1000, 180, 40 from generate_series(0, 20) g on conflict do nothing;
