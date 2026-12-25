set local statement_timeout = '20s';
-- Rollback test for migration 095 (data care, bundle A). Built by onboarding/tests/data-care-rollback.js, which puts the whole migration
-- inside the block (left out when 095 is already there), so one statement applies it, runs the checks and then raises, which undoes it
-- all: no function, row, index or trigger is kept. The output is one line: "all N checks passed" or "PROBLEMS: ...".
-- Local first (tests/data-care-build.sh makes the stand-in). It is also what the practice run on live reads, once Tim says so
-- (tests/data-care-practice.sql, this output kept in the repository).
-- Invented data only: streets "Rbdc ...", suburbs "Saint Rbton", "Rbvale" and "Mount Rbpeak", emails at example.com, numbers 021 000 0xxx.
-- Of the rows already there it only counts and compares; it prints none of them. Nothing is emailed or texted.
do $t$
declare n int := 0; bad text := ''; x text; j jsonb; j2 jsonb; f jsonb; r record; k int; b bigint; b2 bigint;
  td date := (now() at time zone 'Pacific/Auckland')::date; tm date; lm date;
  agent text := '{"sub":"00000000-0000-4000-8000-0000000000d1","email":"rb-care-agent@example.com","role":"authenticated"}';
  other text := '{"sub":"00000000-0000-4000-8000-0000000000d2","email":"rb-care-owner@example.com","role":"authenticated"}';
  s1 uuid; s2 uuid; s3 uuid; s4 uuid; s5 uuid; s6 uuid; g1 uuid; h1 uuid; pid uuid; a1 uuid; a2 uuid; c1 uuid; c2 uuid; c3 uuid; run uuid;
  was jsonb; med jsonb; key_before text; old_at timestamptz := now() - interval '200 days'; mid_at timestamptz := now() - interval '20 days'; guards text; others text;
  touched text[] := array['appraisal_joined_suburbs', 'appraisal_suburb_sales', 'agent_market_sales_review', 'sales_medians', 'agent_sales_medians', 'agent_sales_library', 'sales_correct_set', 'appraisal_comp_library',
    'for_sale_homes_rules', 'agent_for_sale_near', 'agent_for_sale_list', 'sales_file', 'agent_sales_import', 'agent_sales_run_start', 'agent_appraisal_send', 'sales_file_advert'];
  fresh text[] := array['sales_advert_named', 'suburb_one_spelling', 'agent_sales_suburb_names', 'agent_sales_gaps'];
begin
  perform set_config('lock_timeout', '5s', true);   -- a row somebody holds stops the test, never the portal
  tm := date_trunc('month', td)::date; lm := (tm - interval '1 month')::date;
  insert into public.agents (email, name) values ('rb-care-agent@example.com', 'RB Agent') on conflict do nothing;
  perform set_config('request.jwt.claims', agent, true);

  -- ═══ before 095, as it stands today: the same suburb filed three ways ═══
  -- (written straight in, so this part is the same whether or not 095 is there already)
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, property_type, source, listing_id, gathered_at, created_at) values
    ('St Rbton', td - 40, 500000, '1 Rbdc Street', 3, 'House', 'reinz', 'RBDC-1', old_at, old_at) returning id into s1;
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, property_type, source, gathered_at, created_at) values
    ('St. Rbton', td - 50, 600000, '2 Rbdc Street', 3, 'House', 'reinz', old_at, old_at) returning id into s2;
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, property_type, source, gathered_at, created_at) values
    ('Saint Rbton', td - 60, 700000, '3 Rbdc Street', 3, 'House', 'reinz', old_at, old_at) returning id into s3;
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, property_type, source, gathered_at, created_at) values
    ('Rbvale', td - 70, 400000, '4 Rbdc Street', 3, 'House', 'reinz', old_at, old_at) returning id into s4;
  insert into public.sale_removals (sale_id, suburb, sold_on, price, address, removed_by, removed_at) values (gen_random_uuid(), 'St Rbton', td - 90, 333000, '', 'rb', old_at);
  insert into public.suburb_groups (name, suburbs, mode) values ('RB joined', array['st rbton', 'Rbvale', 'Saint Rbton'], 'one_suburb') returning id into g1;
  insert into public.for_sale_homes (address, suburb, price, status, listed_on) values ('9 Rbdc Street', 'St Rbton', 650000, 'for_sale', td - 10) returning id into h1;
  insert into public.properties (address) values ('RB 5 Rbdc Street, St Rbton') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role, source) values (pid, 1, 'Robin Rbcare', 'Robin', 'rb-care-owner@example.com', 'owner', 'agreement');
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values
    (pid, 'RB draft', 'RB 5 Rbdc Street, St Rbton', 'draft', '{"v":1,"suburb":"St Rbton"}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"para","text":"RB words."}]') returning id into a1;
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values
    (pid, 'RB sent', 'RB 5 Rbdc Street, St Rbton', 'draft', '{"v":1,"suburb":"St Rbton"}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"para","text":"RB words."}]') returning id into a2;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on) values (a1, 1, 'sold', '1 Rbdc Street', 'St Rbton', 500000, td - 40) returning id into c1;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, bedrooms) values (a2, 1, 'sold', '1 Rbdc Street', 'St Rbton', 500000, td - 40, 3) returning id into c2;
  if to_regprocedure('public.suburb_one_spelling()') is not null then   -- only where 095 is already in: its rules have just folded them, so they are put back as typed
    alter table public.market_sales disable trigger user; alter table public.suburb_groups disable trigger user; alter table public.for_sale_homes disable trigger user; alter table public.appraisal_comps disable trigger user;
    update public.market_sales set suburb = 'St Rbton' where id = s1; update public.market_sales set suburb = 'St. Rbton' where id = s2;
    update public.suburb_groups set suburbs = array['st rbton', 'Rbvale', 'Saint Rbton'] where id = g1;
    update public.for_sale_homes set suburb = 'St Rbton' where id = h1;
    update public.appraisal_comps set suburb = 'St Rbton' where id in (c1, c2);
    alter table public.market_sales enable trigger user; alter table public.suburb_groups enable trigger user; alter table public.for_sale_homes enable trigger user; alter table public.appraisal_comps enable trigger user;
  end if;
  j := public.agent_appraisal_send(a2, array['rb-care-owner@example.com'], 'RB subject', E'Hello Robin,\n\n[the appraisal link]\n\nTim');
  n := n + 1; if exists (select 1 from public.market_sales where id = s1 and suburb <> 'St Rbton') then bad := bad || 'THE TEST ROWS ARE NOT AS TYPED; '; end if;
  select md5(string_agg(concat_ws('~', m.id, m.addr_key, m.gathered_at, m.created_at), '|' order by m.id)) into key_before from public.market_sales m;
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into x from public.appraisal_snapshots q;
  was := jsonb_build_object('sealed', x, 'sent_comps', (select md5(string_agg(to_jsonb(c)::text, '|' order by c.id)) from public.appraisal_comps c join public.appraisal_views v on v.id = c.appraisal_id where v.status = 'sent'),
    'homes', (select md5(string_agg(concat_ws('~', h.id, h.status, h.sale_id, h.addr_key), '|' order by h.id)) from public.for_sale_homes h), 'texts', (select count(*) from public.text_log), 'sales', (select count(*) from public.market_sales));
  select string_agg(p.proname || ':' || coalesce(p.proacl::text, '') || ':' || p.proowner || ':' || p.prosecdef || ':' || p.provolatile::text || ':' || coalesce(p.proconfig::text, '') || ':' || pg_get_function_arguments(p.oid) || ':' || pg_get_function_result(p.oid), ',' order by p.proname)
    into guards from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (touched);
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (touched) and p.proname <> all (fresh);
  perform set_config('request.jwt.claims', '', true);

  -- 095 (A HOLDING NUMBER, settled at go-live): data care, bundle A (DATA-CARE-PLAN.md). NOT applied.
--
-- Additive only: no new table and no new column. New: one trigger function on two tables, two reads for the update run, one unique index.
-- Replaced, each from its newest file (compared with live by md5 of the body on 24 December 2026, and named above each), with the same
-- arguments and grants: the functions that find or file a sale by its suburb, agent_sales_import, agent_sales_run_start and
-- agent_appraisal_send. No signed, sent or sealed record is touched, and guard_signed_agreement and appraisal_seal_of are as they were.
--
--   1a  one spelling per suburb: report_suburb (068) everywhere a sale is filed or found by suburb, the rows held brought into line, and
--       agent_sales_suburb_names (lookalike and new names, for the update's message).
--   1b  agent_sales_import takes sale_id (which stored sale this is) and dry_run (all of it, then undone), and says what changed.
--   1c, 1d  agent_sales_gaps: the held sales with no bathroom count or no photos; blanks_only and looked on a sale that is filed again.
--   1f  agent_sales_run_start begins from the month the last finished update reached.
--   13  agent_appraisal_send refuses an advertisement that holds the contact line.
--   14  a library photo is filed once on a comparable.

do $$ begin
  if to_regprocedure('public.sales_file_advert(jsonb, text, timestamptz)') is null or to_regclass('public.named_shares') is null then
    raise exception 'The adverts (091) and appraisal sharing (092) go live before this one'; end if;
end $$;

-- ═══════════════ 1a. one spelling per suburb ═══════════════
-- report_suburb (068) is the one rule: "St Clair", "St. Clair" and "Saint Clair" are all "Saint Clair". ap_suburb_name (039) is left
-- alone: sales_kind and the generated addr_key lean on it.

-- a sale's suburb, or a suburb group's list, written straight to its table (the page writes suburb_groups itself; an agent may write
-- market_sales) is stored in the one spelling too. A group never lists one suburb twice. (A trigger's function: nobody can call it, and
-- each table's own row rules already let only the agent write.)
create function public.suburb_one_spelling() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_table_name = 'market_sales' then
    new.suburb := left(public.report_suburb(new.suburb), 100);
  elsif tg_table_name = 'suburb_groups' then
    select coalesce(array_agg(q.nm order by q.ord), '{}') into new.suburbs from (
      select distinct on (lower(public.report_suburb(u.sb))) public.report_suburb(u.sb) nm, u.ord
        from unnest(new.suburbs) with ordinality as u(sb, ord) order by lower(public.report_suburb(u.sb)), u.ord) q;
  end if;
  return new;
end $$;
revoke all on function public.suburb_one_spelling() from public, anon, authenticated;
create trigger market_sales_one_spelling before insert or update of suburb on public.market_sales for each row execute function public.suburb_one_spelling();
create trigger suburb_groups_one_spelling before insert or update of suburbs on public.suburb_groups for each row execute function public.suburb_one_spelling();

-- appraisal_joined_suburbs (040_appraisal_suburb_homes.sql, as live), on the one spelling: the suburb, then each suburb joined with it as one
create or replace function public.appraisal_joined_suburbs(p_suburb text) returns text[]
language plpgsql stable set search_path = public as $$
declare sub text := public.report_suburb(p_suburb); others text[];
begin
  if sub = '' then return '{}'; end if;
  select coalesce(array_agg(q.nm order by lower(q.nm) collate "C"), '{}') into others from (
    select distinct on (lower(public.report_suburb(u.sb))) public.report_suburb(u.sb) nm
      from public.suburb_groups g, unnest(g.suburbs) with ordinality as u(sb, ord)
     where g.mode = 'one_suburb' and exists (select 1 from unnest(g.suburbs) as w(sb) where lower(public.report_suburb(w.sb)) = lower(sub))
       and public.report_suburb(u.sb) <> '' and lower(public.report_suburb(u.sb)) <> lower(sub)
     order by lower(public.report_suburb(u.sb)), g.name collate "C", g.id, u.ord) q;
  return array[sub] || others;
end $$;

-- appraisal_suburb_sales (054_sales_library.sql, as live), on the one spelling
create or replace function public.appraisal_suburb_sales(p_suburb text) returns jsonb
language plpgsql stable set search_path = public as $$
declare sub text := public.report_suburb(p_suburb); td date := (now() at time zone 'Pacific/Auckland')::date; fd date; subs text[]; ssales jsonb;
begin
  if sub = '' then return null; end if;
  fd := (td - interval '12 months')::date;
  subs := public.appraisal_joined_suburbs(sub);
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('suburb', s.suburb, 'sold_on', s.sold_on, 'price', s.price, 'address', s.address, 'bedrooms', s.bedrooms,
      'bathrooms', s.bathrooms, 'floor_m2', s.floor_m2, 'land_m2', s.land_m2, 'days_to_sell', s.days_to_sell, 'source', s.source))
      order by s.sold_on desc, s.address collate "C", s.price, s.id), '[]'::jsonb)
    into ssales from public.sales_library_read('prospects') s
   where s.sold_on >= fd and s.sold_on <= td and lower(public.report_suburb(s.suburb)) = any (select lower(z.sb) from unnest(subs) as z(sb))
     and not s.left_out and s.home and s.counts;
  return jsonb_build_object('suburb', sub, 'suburbs', to_jsonb(subs),
    'area', case when cardinality(subs) < 2 then sub else array_to_string(subs[1:cardinality(subs) - 1], ', ') || ' and ' || subs[cardinality(subs)] end,
    'from', to_char(fd, 'YYYY-MM-DD'), 'to', to_char(td, 'YYYY-MM-DD'), 'rows', ssales);
end $$;

-- agent_market_sales_review (054_sales_library.sql, as live), on the one spelling
create or replace function public.agent_market_sales_review() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare td date := (now() at time zone 'Pacific/Auckland')::date; fd date; res jsonb; n bigint;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  fd := (td - interval '12 months')::date;
  select count(*) into n from public.market_sales where not from_comps or past_year_in;
  with s as (select r.*, lower(public.report_suburb(r.suburb)) k from public.sales_library_read('tim') r where r.sold_on >= fd and r.sold_on <= td and r.counts),
  keys as (select s.k, min(public.report_suburb(s.suburb)) nm from s group by s.k),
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

-- sales_medians (054_sales_library.sql, as live), on the one spelling, however the suburbs asked for are written
create or replace function public.sales_medians(p_suburbs text[], p_from date, p_to date) returns jsonb
language sql stable security definer set search_path = public as $$
  with s as (select r.* from public.sales_library_read('prospects') r
     where r.counts and r.sold_on >= p_from and r.sold_on <= p_to and (p_suburbs is null or lower(public.report_suburb(r.suburb)) = any (array(select lower(public.report_suburb(z)) from unnest(p_suburbs) z)))),
  line as (select s.id, jsonb_strip_nulls(jsonb_build_object('id', s.id, 'address', s.address, 'suburb', s.suburb, 'sold_on', s.sold_on, 'price', s.price,
      'property_type', s.property_type, 'kind', s.kind, 'non_market', s.left_out)) j, s.kind, s.left_out, s.price, s.sold_on, s.address from s),
  k as (select kk.kind, count(l.id) filter (where not l.left_out) n,
      percentile_cont(0.5) within group (order by l.price) filter (where not l.left_out) med,
      coalesce(jsonb_agg(l.j order by l.sold_on desc, l.address collate "C", l.id) filter (where not l.left_out), '[]'::jsonb) sales
    from (values ('home'), ('section'), ('lifestyle'), ('other')) kk(kind) left join line l on l.kind = kk.kind group by kk.kind)
  select jsonb_build_object('from', p_from, 'to', p_to,
    'kinds', (select jsonb_object_agg(k.kind, jsonb_strip_nulls(jsonb_build_object('n', k.n,
        'median', case when k.n > 0 and (k.kind = 'home' or (k.kind in ('section', 'lifestyle') and k.n > 2)) then round(k.med) end,
        'sales', case when k.kind <> 'home' and not (k.kind in ('section', 'lifestyle') and k.n > 2) then k.sales end))) from k),
    'non_market', (select coalesce(jsonb_agg(l.j order by l.sold_on desc, l.address collate "C", l.id), '[]'::jsonb) from line l where l.left_out))
$$;

-- agent_sales_medians (054_sales_library.sql, as live), on the one spelling
create or replace function public.agent_sales_medians(p_filter jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare f jsonb := case when jsonb_typeof(p_filter) = 'object' then p_filter else '{}'::jsonb end; td date := (now() at time zone 'Pacific/Auckland')::date; fd date; t2 date; subs text[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  fd := coalesce(public.appraisal_pack_date(f->'from', 'from'), (td - interval '12 months')::date); t2 := coalesce(public.appraisal_pack_date(f->'to', 'to'), td);
  if coalesce(f->>'group', '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    select array(select lower(public.report_suburb(u)) from unnest(g.suburbs) u) into subs from public.suburb_groups g where g.id = (f->>'group')::uuid;
    subs := coalesce(subs, '{}');
  elsif public.report_suburb(f->>'suburb') <> '' then
    subs := array(select lower(z) from unnest(public.appraisal_joined_suburbs(f->>'suburb')) z);
  end if;
  return public.sales_medians(subs, fd, t2) || jsonb_build_object('suburbs', to_jsonb(subs));
end $$;

-- agent_sales_library (054_sales_library.sql, as live): the group filter and the search on the one spelling
create or replace function public.agent_sales_library(p_filter jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare qf text; f jsonb := case when jsonb_typeof(p_filter) = 'object' then p_filter else '{}'::jsonb end; q text; grp uuid; subs text[]; fd date; td date; lo int; hi int; ty text;
  pg int; sz int := 50; tot bigint; rows_ jsonb; groups_ jsonb; types_ jsonb; stored bigint;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  q := lower(btrim(coalesce(f->>'q', '')));
  if q ~ '\m(st\.?|saint)\s' then qf := regexp_replace(q, '\m(st\.?|saint)\s+', 'saint ', 'g'); end if;   -- 095: "st clair" still finds "Saint Clair"
  if coalesce(f->>'group', '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    grp := (f->>'group')::uuid;
    select array(select lower(public.report_suburb(u)) from unnest(g.suburbs) u) into subs from public.suburb_groups g where g.id = grp;
  end if;
  fd := public.appraisal_pack_date(f->'from', 'from'); td := public.appraisal_pack_date(f->'to', 'to');
  lo := public.appraisal_pack_num(f->'min', 0, 999999999, 'min')::integer; hi := public.appraisal_pack_num(f->'max', 0, 999999999, 'max')::integer;
  ty := lower(btrim(coalesce(f->>'type', '')));
  pg := greatest(0, coalesce(case when (f->>'page') ~ '^[0-9]{1,5}$' then (f->>'page')::int end, 0));
  select count(*) into stored from public.market_sales;
  with s as (select r.* from public.sales_library_read('tim') r
     where (q = '' or position(q in lower(r.address || ' ' || r.suburb)) > 0
          or (qf is not null and position(qf in regexp_replace(lower(r.address || ' ' || r.suburb), '\m(st\.?|saint)\s+', 'saint ', 'g')) > 0))
       and (grp is null or lower(public.report_suburb(r.suburb)) = any (coalesce(subs, '{}')))
       and (fd is null or r.sold_on >= fd) and (td is null or r.sold_on <= td)
       and (lo is null or r.price >= lo) and (hi is null or r.price <= hi)
       and (ty = '' or (ty = 'homes' and r.home) or (ty = 'not_homes' and not r.home) or (ty = 'sections' and r.kind = 'section') or (ty = 'lifestyle' and r.kind = 'lifestyle')
            or (ty = 'other' and r.kind = 'other') or (ty not in ('homes', 'not_homes', 'sections', 'lifestyle', 'other') and lower(btrim(r.property_type)) = ty)))
  select (select count(*) from s),
    (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'address', t.address, 'suburb', t.suburb, 'sold_on', t.sold_on, 'price', t.price, 'method', t.method,
        'bedrooms', t.bedrooms, 'bathrooms', t.bathrooms, 'living_areas', t.living_areas, 'floor_m2', t.floor_m2, 'land_m2', t.land_m2, 'property_type', t.property_type,
        'home', t.home, 'kind', t.kind, 'left_out', t.left_out, 'source', t.source, 'property_id', t.property_id, 'photo', t.photos->0->>'path', 'photos_n', jsonb_array_length(t.photos),
        'photos_earlier', t.photos_earlier, 'from_comps', t.from_comps, 'past_year_in', t.past_year_in, 'corrected', (select coalesce(jsonb_agg(k order by k), '[]'::jsonb) from jsonb_object_keys(t.corrections) k),
        'notes_n', jsonb_array_length(t.notes)) order by t.sold_on desc, t.address collate "C", t.id), '[]'::jsonb)
       from (select * from s order by s.sold_on desc, s.address collate "C", s.id offset pg * sz limit sz) t)
    into tot, rows_;
  select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name) order by g.name collate "C", g.id), '[]'::jsonb) into groups_ from public.suburb_groups g;
  select coalesce(jsonb_agg(t order by t collate "C"), '[]'::jsonb) into types_ from (select distinct lower(btrim(property_type)) t from public.market_sales where btrim(property_type) <> '') q2;
  return jsonb_build_object('stored', stored, 'total', tot, 'page', pg, 'size', sz, 'rows', rows_, 'groups', groups_, 'types', types_);
end $$;

-- sales_correct_set (091_comparable_adverts.sql, live just before this): Tim's own correction of a suburb is kept in the one spelling
create or replace function public.sales_correct_set(p_sale uuid, p_field text, p_value jsonb, p_note text, p_who text) returns void
language plpgsql security definer set search_path = public as $$
declare r public.market_sales; k text; v jsonb := p_value; ps boolean := p_field in ('sold_on', 'price', 'method', 'days_to_sell', 'listing_id', 'ad_text');
begin
  -- 095: a suburb Tim corrects is kept in the one spelling
  if p_field = 'suburb' and jsonb_typeof(v) = 'string' then v := to_jsonb(left(public.report_suburb(v #>> '{}'), 100)); end if;
  select * into r from public.market_sales where id = p_sale;
  if not found then raise exception 'That sale isn''t stored'; end if;
  k := coalesce(r.addr_key, 'sale:' || r.id::text);
  update public.sale_corrections set cleared_at = now(), cleared_by = p_who
   where cleared_at is null and field = p_field and ((ps and sale_id = r.id) or (not ps and sale_id is null and prop_key = k and sold_on = r.sold_on));
  if v is not null then
    insert into public.sale_corrections (prop_key, sale_id, sold_on, field, value, was, was_source, was_at, note, set_by)
      values (k, case when ps then r.id end, r.sold_on, p_field, v, to_jsonb(r)->p_field,
        coalesce(r.field_sources->p_field->>'source', r.source), coalesce((r.field_sources->p_field->>'at')::timestamptz, r.gathered_at), left(coalesce(p_note, ''), 1000), p_who);
  end if;
end $$;

-- appraisal_comp_library (054_sales_library.sql, as live): a comparable on an appraisal not yet sent is kept in the one spelling (a sent one never changes)
create or replace function public.appraisal_comp_library() returns trigger
language plpgsql security definer set search_path = public as $$
declare x record; syncing boolean := coalesce(current_setting('app.sales_sync', true), '') = 'on'; res jsonb; p jsonb; md text; figs boolean;
begin
  -- a sent appraisal's comparables never change: left to 034's guard, which refuses it
  if exists (select 1 from public.appraisal_views v where v.id = new.appraisal_id and v.status = 'sent') then return new; end if;
  new.suburb := left(public.report_suburb(new.suburb), 100);   -- 095: a comparable on a draft shows the one spelling
  -- the sale was removed (the database clears the link): the comparable keeps its own figures, and nothing is filed again
  if tg_op = 'UPDATE' and old.sale_id is not null and new.sale_id is null then return new; end if;
  md := case when new.source = 'tim' then 'tim' else 'comp' end;
  figs := tg_op = 'INSERT' or new.suburb is distinct from public.report_suburb(old.suburb) or new.sold_on is distinct from old.sold_on or new.price is distinct from old.price
    or new.method is distinct from old.method or new.bedrooms is distinct from old.bedrooms or new.bathrooms is distinct from old.bathrooms
    or new.living_areas is distinct from old.living_areas or new.floor_m2 is distinct from old.floor_m2 or new.land_m2 is distinct from old.land_m2
    or new.days_to_sell is distinct from old.days_to_sell or new.address is distinct from old.address or new.status is distinct from old.status;
  if new.sale_id is null then
    -- a sold comparable's lookup goes into the library (never linked: only picking from the library links). Its own figures never change.
    if figs and new.status = 'sold' and btrim(new.suburb) <> '' and new.sold_on is not null and new.price is not null then
      begin
        res := public.sales_file(jsonb_build_object('address', new.address, 'suburb', new.suburb, 'sold_on', new.sold_on, 'price', new.price, 'method', nullif(new.method, ''),
          'bedrooms', new.bedrooms, 'bathrooms', new.bathrooms, 'living_areas', new.living_areas, 'floor_m2', new.floor_m2, 'land_m2', new.land_m2,
          'days_to_sell', new.days_to_sell, 'ref', new.source_ref)
          || case when tg_op = 'UPDATE' then jsonb_build_object('correct', to_jsonb(array_remove(array[
               case when new.price is distinct from old.price then 'price' end, case when new.method is distinct from old.method then 'method' end,
               case when new.bedrooms is distinct from old.bedrooms then 'bedrooms' end, case when new.bathrooms is distinct from old.bathrooms then 'bathrooms' end,
               case when new.living_areas is distinct from old.living_areas then 'living_areas' end, case when new.floor_m2 is distinct from old.floor_m2 then 'floor_m2' end,
               case when new.land_m2 is distinct from old.land_m2 then 'land_m2' end, case when new.days_to_sell is distinct from old.days_to_sell then 'days_to_sell' end], null)))
             else '{}'::jsonb end,
          new.source, coalesce(new.gathered_at, now()), null, md);
        if (res->>'corrected')::boolean then perform public.sales_sync_comps(array[(res->>'id')::uuid], new.id); end if;
      exception when others then null;   -- a lookup the library can't take stays the comparable's own
      end;
    end if;
    return new;
  end if;
  if tg_op = 'UPDATE' and not syncing and old.sale_id is not distinct from new.sale_id and figs then
    -- newer figures for a linked comparable: a lookup fills the library's blanks; figures Tim typed are his corrections
    select jsonb_strip_nulls(jsonb_build_object(
      'price', case when new.price is distinct from old.price then new.price end, 'method', case when new.method is distinct from old.method then nullif(new.method, '') end,
      'bedrooms', case when new.bedrooms is distinct from old.bedrooms then new.bedrooms end, 'bathrooms', case when new.bathrooms is distinct from old.bathrooms then new.bathrooms end,
      'living_areas', case when new.living_areas is distinct from old.living_areas then new.living_areas end,
      'floor_m2', case when new.floor_m2 is distinct from old.floor_m2 then new.floor_m2 end, 'land_m2', case when new.land_m2 is distinct from old.land_m2 then new.land_m2 end,
      'days_to_sell', case when new.days_to_sell is distinct from old.days_to_sell then new.days_to_sell end)) into p;
    if p <> '{}'::jsonb then
      begin
        res := public.sales_file(p, new.source, coalesce(new.gathered_at, now()), new.sale_id, md);
        if (res->>'corrected')::boolean then perform public.sales_sync_comps(array[new.sale_id], new.id); end if;
      exception when others then null;
      end;
    end if;
  end if;
  -- a linked comparable's figures are the library's (Tim's corrections applied)
  select * into x from public.sales_library_read('tim', array[new.sale_id]);
  if found then
    new.suburb := left(x.suburb, 100); new.price := x.price; new.sold_on := x.sold_on; new.days_to_sell := x.days_to_sell;
    new.bedrooms := x.bedrooms; new.bathrooms := x.bathrooms; new.living_areas := x.living_areas; new.floor_m2 := x.floor_m2; new.land_m2 := x.land_m2;
    if public.appraisal_wording_problem(to_jsonb(coalesce(x.method, ''))) = '' then new.method := coalesce(x.method, ''); end if;
  end if;
  return new;
end $$;

-- for_sale_homes_rules (067_for_sale_library.sql, as live): a home for sale is kept in the one spelling
create or replace function public.for_sale_homes_rules() returns trigger
language plpgsql security definer set search_path = public as $$
declare sid uuid;
begin
  new.suburb := public.report_suburb(new.suburb);   -- 095: the one spelling, whoever writes the row
  -- a sold home whose own details changed (its address, suburb, listing number, listing date, or the sales Tim said aren't its own: on
  -- the list page, or through a comparable) is checked against its sale again (as Tim's corrections leave the sale): one that no longer
  -- fits is cleared, and the home goes back on the market below
  if tg_op = 'UPDATE' and old.status = 'sold' and new.status = 'sold' and new.sale_id is not null and new.sale_id is not distinct from old.sale_id
     and (new.address, new.suburb, new.listing_id, new.listed_on, new.not_sale_ids) is distinct from (old.address, old.suburb, old.listing_id, old.listed_on, old.not_sale_ids)
     and not exists (select 1 from public.for_sale_sales(array[new.sale_id]) x where public.for_sale_sale_fits(new, x.id, x.addr_key, x.listing_id, x.sold_on)) then
    new.sale_id := null;
  end if;
  -- the sale it was marked with is gone (Tim removed it from the Sales library: market_sales' on delete set null, or the sale no longer
  -- fits): on the market again and matched afresh; kept as withdrawn instead when the home is on the list again under a newer listing
  -- (one open row per address), so removing a sale is never refused because of this list. Withdrawn this way is recorded as the list's
  -- own doing (field_sources.withdrawn source auto), so the page never says Tim marked it, with why: sale_removed when the sale is no
  -- longer in market_sales (Tim removed it: on delete set null runs after the sale is gone), else no_longer_fits (the home's own details,
  -- or the sale's, changed so it no longer fits)
  if tg_op = 'UPDATE' and old.status = 'sold' and new.status = 'sold' and old.sale_id is not null and new.sale_id is null then
    new.status := case when exists (select 1 from public.for_sale_homes x where x.id <> new.id and x.status in ('offered', 'for_sale')
      and x.addr_key = public.sales_addr_key(new.address, new.suburb)) then 'withdrawn' else 'for_sale' end;
    if new.status = 'withdrawn' then new.field_sources := new.field_sources || jsonb_build_object('withdrawn', jsonb_build_object('source', 'auto', 'at', now(),
      'why', case when exists (select 1 from public.market_sales s where s.id = old.sale_id) then 'no_longer_fits' else 'sale_removed' end)); end if;
  end if;
  -- offered_for, offered_for_more and fill_asked_at (waiting for Claude to load its details) only while offered (not yet Tim's); a
  -- sale only while sold
  if new.status <> 'offered' then new.offered_for := null; new.offered_for_more := '{}'; new.fill_asked_at := null; end if;
  if new.status <> 'sold' then new.sale_id := null; new.sold_marked_at := null; end if;
  -- a home for sale whose sale is already in market_sales is sold, whichever way it got here (a new row, an offered home Tim ticked, a
  -- corrected address, date or listing number, back on the market). A home only offered (Tim hasn't ticked it) is never marked sold.
  if new.status = 'for_sale' then
    sid := public.for_sale_sold_match(new);
    if sid is not null then new.status := 'sold'; new.sale_id := sid; new.sold_marked_at := now(); end if;
  end if;
  return new;
end $$;

-- agent_for_sale_near (067_for_sale_library.sql, as live), on the one spelling
create or replace function public.agent_for_sale_near(p_appraisal uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare a public.appraisal_views; sub text; subs text[]; rows_ jsonb; ids uuid[]; gs jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into a from public.appraisal_views where id = p_appraisal;
  if not found then raise exception 'Appraisal not found'; end if;
  sub := public.report_suburb(coalesce(nullif(btrim(coalesce(a.setup->>'suburb', '')), ''), public.appraisal_addr_parts(coalesce(a.address, ''))->>'suburb', ''));
  subs := case when sub = '' then '{}'::text[] else public.appraisal_joined_suburbs(sub) end;
  with o as (select h.id, h.listed_on, h.address, case when h.status = 'offered' then 0 when lower(public.report_suburb(h.suburb)) = any (select lower(z) from unnest(subs) z) then 1 else 2 end g
      from public.for_sale_homes h
     where (h.status = 'for_sale' or (h.status = 'offered' and (h.offered_for = a.id or a.id = any (h.offered_for_more))))
       and not exists (select 1 from public.appraisal_comps c where c.appraisal_id = a.id and c.for_sale_id = h.id)),
  t as (select o.id, o.g, row_number() over (order by o.g, o.listed_on desc nulls last, o.address collate "C", o.id) n from o)
  select array_agg(t.id order by t.n), jsonb_object_agg(t.id::text, t.g) into ids, gs from t where t.n <= 80;
  select coalesce(jsonb_agg(z.e || jsonb_build_object('near', case (gs->>(z.e->>'id'))::int when 0 then 'here' when 1 then 'suburb' else 'other' end,
      'appraisals', (select count(distinct c.appraisal_id) from public.appraisal_comps c where c.for_sale_id = (z.e->>'id')::uuid and c.appraisal_id <> a.id)) order by z.o), '[]'::jsonb)
    into rows_ from jsonb_array_elements(public.for_sale_rows_json(ids)) with ordinality as z(e, o);
  return jsonb_build_object('appraisal_id', a.id, 'suburb', sub, 'suburbs', to_jsonb(subs), 'rows', rows_);
end $$;

-- agent_for_sale_list (067_for_sale_library.sql, as live): the search on the one spelling
create or replace function public.agent_for_sale_list(p_filter jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare qf text; f jsonb := case when jsonb_typeof(p_filter) = 'object' then p_filter else '{}'::jsonb end; st text; q text; cnt jsonb; tot bigint; pg int; sz int := 50; ids uuid[];
  td date := (now() at time zone 'Pacific/Auckland')::date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  st := coalesce(nullif(lower(btrim(coalesce(f->>'status', ''))), ''), 'for_sale');
  if st not in ('for_sale', 'to_check', 'sold', 'withdrawn', 'all') then raise exception 'Choose For sale, To check, Sold, Withdrawn or All'; end if;
  q := lower(btrim(coalesce(f->>'q', '')));
  if q ~ '\m(st\.?|saint)\s' then qf := regexp_replace(q, '\m(st\.?|saint)\s+', 'saint ', 'g'); end if;   -- 095: "st clair" still finds "Saint Clair"
  pg := greatest(0, coalesce(case when (f->>'page') ~ '^[0-9]{1,5}$' then (f->>'page')::int end, 0));
  -- Still for sale? (ask): for sale, and 12 weeks (84 days) since it was listed, last checked or joined the list, whichever is latest
  with m as (select h.id, h.status, h.listed_on, h.address,
      h.status = 'for_sale' and td - greatest(h.listed_on, h.checked_on, (h.created_at at time zone 'Pacific/Auckland')::date) >= 84 ask,
      (position(q in lower(h.address || ' ' || h.suburb)) > 0
        or (qf is not null and position(qf in regexp_replace(lower(h.address || ' ' || h.suburb), '\m(st\.?|saint)\s+', 'saint ', 'g')) > 0)) hit
      from public.for_sale_homes h where h.status <> 'offered' and not (h.status = 'withdrawn' and coalesce(h.field_sources->'withdrawn'->>'why', '') = 'removed'))
  select jsonb_build_object('for_sale', count(*) filter (where m.status = 'for_sale'), 'sold', count(*) filter (where m.status = 'sold'),
      'to_check', count(*) filter (where m.ask), 'withdrawn', count(*) filter (where m.status = 'withdrawn')),
    count(*) filter (where (st = 'all' or (st = 'to_check' and m.ask) or m.status = st) and (q = '' or m.hit)),
    (select array_agg(z.id order by z.o) from (select y.id, row_number() over (order by y.ask desc, y.status = 'for_sale' desc, y.listed_on desc nulls last, y.address collate "C", y.id) o
        from m y where (st = 'all' or (st = 'to_check' and y.ask) or y.status = st) and (q = '' or y.hit)
        order by o offset pg * sz limit sz) z)
    into cnt, tot, ids from m;
  return jsonb_build_object('status', st, 'counts', cnt, 'total', tot, 'page', pg, 'size', sz, 'rows', public.for_sale_rows_json(ids));
end $$;

-- the suburb names to say in an update's message: names in the library that differ only by case, spaces, punctuation, St or Saint, or Mount
-- or Mt (report_sub_key, 069, which the sales report already uses), and any name an update has filed for the first time since p_since (the
-- start of the latest update unless given). It only reads: nothing is changed by it.
create function public.agent_sales_suburb_names(p_since timestamptz default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare since timestamptz; look jsonb; fresh jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  since := coalesce(p_since, (select max(started_at) from public.sales_runs), now() - interval '7 days');
  with s as materialized (select btrim(r.suburb) nm, m.created_at, r.from_comps from public.sales_library_read('export') r join public.market_sales m on m.id = r.id),
  n as (select s.nm, replace(public.report_sub_key(public.report_suburb(s.nm)), ' ', '') k, count(*) n, min(s.created_at) first_at,
      bool_or(not s.from_comps and s.created_at >= since) upd from s group by s.nm)
  select (select coalesce(jsonb_agg(q.names order by q.k), '[]'::jsonb) from (select n.k, jsonb_agg(jsonb_build_object('name', n.nm, 'sales', n.n) order by n.n desc, n.nm collate "C") names
        from n group by n.k having count(*) > 1) q),
    (select coalesce(jsonb_agg(jsonb_build_object('name', n.nm, 'sales', n.n) order by n.nm collate "C"), '[]'::jsonb) from n
      where n.upd and n.first_at >= since
        and not exists (select 1 from public.sale_removals x where x.removed_at < since and lower(public.report_suburb(x.suburb)) = lower(public.report_suburb(n.nm))))
    into look, fresh;
  return jsonb_build_object('since', since, 'lookalikes', look, 'new_names', fresh);
end $$;
revoke all on function public.agent_sales_suburb_names(timestamptz) from public, anon;
grant execute on function public.agent_sales_suburb_names(timestamptz) to authenticated;

-- sales_file (091_comparable_adverts.sql, live just before this), with the lines marked 095. Besides the one spelling: a sale the update names (p_id) may have its date moved;
-- blanks_only fills what is blank and nothing else; looked remembers that REINZ had none; an exact land figure is never replaced by the
-- same figure rounded; and the answer says each field that changed
create or replace function public.sales_file(p jsonb, p_source text, p_at timestamptz, p_id uuid default null, p_mode text default 'import') returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.market_sales; n public.market_sales; hit boolean := false; sub text; dt date; pr integer; addr text; lid text; ref text; src text; at_ timestamptz;
  inc jsonb; fs jsonb; rj jsonb; k text; prev timestamptz; ch boolean := false; key text; ph jsonb := '[]'::jsonb; e jsonb; pth text; m jsonb; notes jsonb := '[]'::jsonb;
  earlier boolean; la numeric; added boolean := false; cur jsonb; newkey text; fixed boolean := false; who text := left(coalesce(auth.jwt()->>'email', 'agent'), 254);
  same_sale_days constant integer := 7;   -- SL2 (062): a listing number names the same sale only within this many days of its date,
  same_price_days constant integer := 90; -- or, at the same price, within this many (REINZ moved the date)
  bo boolean := p_id is not null and p_mode = 'import' and coalesce(p->>'blanks_only', '') = 'true';   -- 095 1c, 1d: only fills what is blank
  redate boolean := false; flds jsonb := '[]'::jsonb; skey text; tkey text; lk text;                             -- 095 1b
begin
  if coalesce(p_mode, '') not in ('import', 'comp', 'tim', 'backfill') then raise exception 'unknown way of filing'; end if;
  if p is null or jsonb_typeof(p) <> 'object' then raise exception 'not a sale'; end if;
  sub := left(public.report_suburb(public.appraisal_pack_text(p->'suburb', 100)), 100);   -- 095 1a: stored in the one spelling
  dt := public.appraisal_pack_date(p->'sold_on', 'sold_on');
  pr := public.appraisal_pack_num(p->'price', 1, 999999999, 'price')::integer;
  addr := btrim(regexp_replace(coalesce(public.appraisal_pack_text(p->'address', 300), ''), '\s+', ' ', 'g'));
  lid := public.appraisal_pack_text(p->'listing_id', 200);
  ref := public.appraisal_pack_text(p->'ref', 200);
  src := coalesce(lower(public.appraisal_pack_text(p->'source', 20)), p_source, 'reinz');
  if src not in ('reinz', 'relab', 'listing', 'tim', 'other') then raise exception 'unknown source %', src; end if;
  at_ := coalesce(public.appraisal_pack_ts(p->'gathered_at'), p_at, now());
  la := public.appraisal_pack_num(p->'living_areas', 0, 9, 'living_areas');
  if la is not null and la <> round(la) then raise exception 'living_areas must be a whole number'; end if;
  inc := jsonb_strip_nulls(jsonb_build_object('sold_on', dt, 'price', pr, 'method', public.appraisal_pack_text(p->'method', 100),
    'bedrooms', public.appraisal_pack_num(p->'bedrooms', 0, 50, 'bedrooms')::integer, 'bathrooms', round(public.appraisal_pack_num(p->'bathrooms', 0, 50, 'bathrooms'), 1),
    'living_areas', la::smallint, 'floor_m2', round(public.appraisal_pack_num(p->'floor_m2', 0.1, 99999, 'floor_m2'), 1),
    'land_m2', round(public.appraisal_pack_num(p->'land_m2', 0.1, 99999999, 'land_m2'), 1),
    'days_to_sell', public.appraisal_pack_num(p->'days_to_sell', 0, 3650, 'days_to_sell')::integer, 'property_type', public.appraisal_pack_text(p->'property_type', 60),
    'ad_text', public.appraisal_pack_text(p->'ad_text', 8000)));   -- 091: how it was advertised
  -- photos already uploaded to sales-library under sales/: each checked in storage, in order, at most 10
  if jsonb_typeof(p->'photos') = 'array' then
    for e in select x from jsonb_array_elements(p->'photos') with ordinality as q(x, o) order by case when jsonb_typeof(x) = 'object' and (x->>'position') ~ '^[0-9]{1,3}$' then (x->>'position')::int else 1000 end, o loop
      pth := case when jsonb_typeof(e) = 'object' then public.appraisal_pack_text(e->'path', 400) when jsonb_typeof(e) = 'string' then public.appraisal_pack_text(e, 400) end;
      if pth is null or pth !~ '^sales/[A-Za-z0-9][A-Za-z0-9._/-]{0,250}$' or pth like '%..%' then notes := notes || to_jsonb('a photo path must sit under sales/'::text); continue; end if;
      select o.metadata into m from storage.objects o where o.bucket_id = 'sales-library' and o.name = pth limit 1;
      if not found then notes := notes || to_jsonb(('a photo isn''t in storage: ' || pth)::text); continue; end if;
      if coalesce(m->>'mimetype', '') not in ('image/jpeg', 'image/png', 'image/webp') then notes := notes || to_jsonb(('a photo isn''t JPEG, PNG or WebP: ' || pth)::text); continue; end if;
      if exists (select 1 from jsonb_array_elements(ph) y where y->>'path' = pth) then continue; end if;
      if jsonb_array_length(ph) >= 10 then notes := notes || to_jsonb('at most 10 photos: the rest were left out'::text); exit; end if;
      ph := ph || jsonb_build_object('path', pth, 'position', jsonb_array_length(ph) + 1);
    end loop;
  end if;
  earlier := lower(coalesce(p->>'photos_earlier', '')) = 'true';
  -- the match: the sale named, else by listing id, else by source reference, else by property key and date, else (no address) suburb, date and price
  if p_id is not null then
    if p_mode = 'import' then select * into r from public.market_sales where id = p_id for update; else select * into r from public.market_sales where id = p_id; end if;
    hit := found; if not hit then raise exception 'That sale isn''t stored'; end if;
  end if;
  -- SL2 (062): a listing number matches only when no date is given, the dates are within same_sale_days, or the price is the same and
  -- the dates are within same_price_days (a resale under the same listing number is a new sale, never an update of the earlier one):
  -- otherwise the source reference, then the address and date
  if not hit and lid is not null then select * into r from public.market_sales where listing_id = lid;
    hit := found and (dt is null or abs(r.sold_on - dt) <= same_sale_days or (pr is not null and r.price = pr and abs(r.sold_on - dt) <= same_price_days)); end if;
  if not hit and ref is not null then select * into r from public.market_sales where source = src and source_ref = ref; hit := found; end if;
  key := case when sub <> '' then public.sales_addr_key(addr, sub) end;
  -- 095 1b: a sale named by its id, but sent with another home's address and another price, is a wrong match: refused, nothing changed
  if p_mode = 'import' and p_id is not null and r.addr_key is not null and key is not null and key <> r.addr_key and pr is not null and pr <> r.price then
    raise exception 'The address and the price both differ from the sale named, so nothing was changed';
  end if;
  if not hit and sub <> '' and dt is not null then
    if key is not null then select * into r from public.market_sales where addr_key = key and sold_on = dt order by created_at, id limit 1; hit := found;
    elsif addr = '' and pr is not null then
      select * into r from public.market_sales where address = '' and sold_on = dt and price = pr and lower(public.report_suburb(suburb)) = lower(sub)
       order by created_at, id limit 1; hit := found;
    end if;
  end if;
  if not hit then
    if sub = '' or dt is null or pr is null then raise exception 'a sale needs its suburb, sold_on and price'; end if;
    -- a sale Tim removed stays removed, whoever files it (a comparable's lookup or an import), until he lets it back in
    if exists (select 1 from public.sale_removals x where x.restored_at is null and ((lid is not null and x.listing_id = lid and (abs(x.sold_on - dt) <= same_sale_days or (x.price = pr and abs(x.sold_on - dt) <= same_price_days)))   -- SL2 (062): an earlier removed sale never blocks a resale
         or (key is not null and x.addr_key = key and x.sold_on = dt)
         or (key is null and addr = '' and x.address = '' and x.sold_on = dt and x.price = pr and lower(public.report_suburb(x.suburb)) = lower(sub)))) then
      raise exception 'You removed this sale, so it isn''t filed again';
    end if;
    -- SL2 (062): another sale (an earlier sale of the same home) already holds this listing number: filed without it, and said so
    if lid is not null and exists (select 1 from public.market_sales x where x.listing_id = lid) then
      notes := notes || to_jsonb('that listing number is already on another sale, so it was left off this one'::text); lid := null;
    end if;
    select coalesce(jsonb_object_agg(q.key, jsonb_build_object('source', src, 'at', at_)), '{}'::jsonb) into fs from jsonb_each(inc) q;
    if jsonb_array_length(ph) > 0 then fs := fs || jsonb_build_object('photos', jsonb_build_object('source', src, 'at', at_)); end if;
    if addr <> '' then fs := fs || jsonb_build_object('address', jsonb_build_object('source', src, 'at', at_)); end if;
    fs := fs || jsonb_build_object('suburb', jsonb_build_object('source', src, 'at', at_));
    if lid is not null then fs := fs || jsonb_build_object('listing_id', jsonb_build_object('source', src, 'at', at_)); end if;
    insert into public.market_sales (suburb, sold_on, price, address, bedrooms, bathrooms, living_areas, floor_m2, land_m2, property_type, days_to_sell, method,
        source, source_ref, listing_id, gathered_at, photos, photos_earlier, field_sources, from_comps, ad_text)
      values (sub, dt, pr, addr, (inc->>'bedrooms')::integer, (inc->>'bathrooms')::numeric, (inc->>'living_areas')::smallint, (inc->>'floor_m2')::numeric, (inc->>'land_m2')::numeric,
        coalesce(inc->>'property_type', ''), (inc->>'days_to_sell')::integer, coalesce(inc->>'method', ''), src, ref, lid, at_, ph, earlier and jsonb_array_length(ph) > 0, fs, p_mode <> 'import', coalesce(inc->>'ad_text', ''))
      returning * into r;
    -- the same sale filed again after Tim removed it takes up his corrections of that sale again
    update public.sale_corrections sc set sale_id = r.id where sc.cleared_at is null and sc.sale_id is not null and sc.prop_key = coalesce(r.addr_key, '-')
       and sc.sold_on = r.sold_on and not exists (select 1 from public.market_sales x where x.id = sc.sale_id);
    added := true; ch := true;
  elsif p_mode = 'backfill' then
    return jsonb_build_object('id', r.id, 'added', false, 'changed', false, 'corrected', false, 'notes', notes);   -- nothing on a stored sale changes
  else
    fs := r.field_sources; rj := to_jsonb(r);
    skey := coalesce(r.addr_key, 'sale:' || r.id::text);
    -- 095 1b: a sale the run names never becomes a double of another stored sale (its new date, or an address filled in)
    redate := p_mode = 'import' and p_id is not null and not bo and dt is not null and dt <> r.sold_on and at_ >= coalesce((fs->'sold_on'->>'at')::timestamptz, r.gathered_at);
    tkey := case when r.address = '' and addr <> '' then public.sales_addr_key(addr, r.suburb) else r.addr_key end;
    if p_mode = 'import' and p_id is not null and (redate or tkey is distinct from r.addr_key)
       and exists (select 1 from public.market_sales x where x.id <> r.id
         and ((tkey is not null and x.addr_key = tkey) or (tkey is null and x.addr_key is null and lower(public.report_suburb(x.suburb)) = lower(public.report_suburb(r.suburb)) and x.price = r.price))
         and (x.sold_on = case when redate then dt else r.sold_on end or exists (select 1 from public.sale_corrections sc where sc.cleared_at is null and sc.sale_id = x.id and sc.field = 'sold_on'
           and sc.value #>> '{}' = to_char(case when redate then dt else r.sold_on end, 'YYYY-MM-DD')))) then
      raise exception 'Another sale of that home is already held on that date, so nothing was changed on this one';
    end if;
    -- 095 1b: the date moves only when the run says which stored sale this is (p_id) and REINZ's date for it is a newer reading. Its id and
    -- the day it was filed (created_at) stay, so a sale text, which goes by when a sale was filed, never counts it as a new sale.
    if redate then
      if exists (select 1 from public.market_sales x where x.id <> r.id and x.addr_key = r.addr_key and x.sold_on = r.sold_on)
         and exists (select 1 from public.sale_corrections sc where sc.cleared_at is null and sc.sale_id is null and sc.prop_key = skey and sc.sold_on = r.sold_on) then
        raise exception 'Two sales of that home are held on the old date, with your corrections on it, so nothing was changed on this one';
      end if;
      ch := true; rj := jsonb_set(rj, '{sold_on}', to_jsonb(dt)); fs := fs || jsonb_build_object('sold_on', jsonb_build_object('source', src, 'at', at_));
    end if;
    for k in select q.key from jsonb_each(inc) q where q.key <> 'sold_on' loop   -- the date never changes here (Tim corrects it; 095: or the block above)
      -- 095 1b: REINZ's table shows land of a hectare or more in hectares to two places (so to the nearest 100 m2): a figure held that says the
      -- same once rounded is the exact one, and stays
      if p_mode = 'import' and k = 'land_m2' and r.land_m2 is not null and (inc->>'land_m2')::numeric >= 10000 and (inc->>'land_m2')::numeric % 100 = 0
         and round(r.land_m2, -2) = (inc->>'land_m2')::numeric then continue; end if;
      if p_mode = 'import' and not bo then
        prev := coalesce((fs->k->>'at')::timestamptz, r.gathered_at);
        if at_ >= prev then
          if rj->k is distinct from inc->k then rj := jsonb_set(rj, array[k], inc->k); ch := true; end if;
          fs := fs || jsonb_build_object(k, jsonb_build_object('source', src, 'at', at_));
        end if;
      elsif rj->k is null or rj->k = 'null'::jsonb or (k in ('method', 'property_type', 'ad_text') and rj->>k = '') then
        -- a comparable's lookup never replaces a figure already there: it only fills a blank
        rj := jsonb_set(rj, array[k], inc->k); fs := fs || jsonb_build_object(k, jsonb_build_object('source', src, 'at', at_)); ch := true;
      end if;
    end loop;
    -- the address is the property's identity: filled in only while blank (its notes and corrections then move to the property's key);
    -- the suburb never changes (Tim corrects either)
    if r.address = '' and addr <> '' then
      rj := jsonb_set(rj, '{address}', to_jsonb(addr)); fs := fs || jsonb_build_object('address', jsonb_build_object('source', src, 'at', at_)); ch := true;
      newkey := public.sales_addr_key(addr, r.suburb);
    end if;
    if p_mode = 'import' then
      if r.listing_id is null and lid is not null and not exists (select 1 from public.market_sales x where x.listing_id = lid) then
        rj := jsonb_set(rj, '{listing_id}', to_jsonb(lid)); fs := fs || jsonb_build_object('listing_id', jsonb_build_object('source', src, 'at', at_)); ch := true;
      end if;
      if r.source_ref is null and ref is not null and r.source = src and not exists (select 1 from public.market_sales x where x.source = src and x.source_ref = ref) then
        rj := jsonb_set(rj, '{source_ref}', to_jsonb(ref)); ch := true;
      end if;
      if jsonb_array_length(ph) > 0 and (case when bo then jsonb_array_length(r.photos) = 0 else at_ >= coalesce((fs->'photos'->>'at')::timestamptz, r.gathered_at) end) then
        if r.photos is distinct from ph or r.photos_earlier is distinct from earlier then rj := jsonb_set(jsonb_set(rj, '{photos}', ph), '{photos_earlier}', to_jsonb(earlier)); ch := true; end if;
        fs := fs || jsonb_build_object('photos', jsonb_build_object('source', src, 'at', at_));
      end if;
      -- REINZ's own record of a sale first filed from a comparable: it is a market sale now
      if r.from_comps and src = 'reinz' and not bo then rj := jsonb_set(rj, '{from_comps}', 'false'::jsonb); ch := true; end if;
    end if;
    -- 095 1c, 1d: looked at, and REINZ has none: remembered on the sale (field_sources.looked), so it is not asked for again every week
    if p_mode = 'import' and p_id is not null and jsonb_typeof(p->'looked') = 'array' then
      for lk in select x from jsonb_array_elements_text(p->'looked') x where x in ('bathrooms', 'photos') loop
        if (lk = 'bathrooms' and coalesce(rj->'bathrooms', 'null'::jsonb) = 'null'::jsonb) or (lk = 'photos' and jsonb_array_length(rj->'photos') = 0) then
          fs := fs || jsonb_build_object('looked', coalesce(fs->'looked', '{}'::jsonb) || jsonb_build_object(lk, at_));
        end if;
      end loop;
    end if;
    n := jsonb_populate_record(null::public.market_sales, rj);
    if ch or fs is distinct from r.field_sources then
      update public.market_sales set address = n.address, sold_on = n.sold_on, price = n.price, method = n.method, bedrooms = n.bedrooms, bathrooms = n.bathrooms,
          living_areas = n.living_areas, floor_m2 = n.floor_m2, land_m2 = n.land_m2, days_to_sell = n.days_to_sell, property_type = n.property_type, listing_id = n.listing_id,
          source_ref = n.source_ref, photos = n.photos, photos_earlier = n.photos_earlier, from_comps = n.from_comps, ad_text = n.ad_text, field_sources = fs,
          gathered_at = case when p_mode = 'import' and not bo then greatest(r.gathered_at, at_) else r.gathered_at end
        where id = r.id;
    end if;
    if newkey is not null then
      update public.property_notes set prop_key = newkey where prop_key = 'sale:' || r.id::text;
      update public.sale_corrections set prop_key = newkey where prop_key = 'sale:' || r.id::text;
    end if;
    -- 095 1b: Tim's corrections made on this sale go with it to its new date (his notes are on the home, so they need nothing). One left on
    -- that date by a sale since removed gives way to this sale's own, and is kept, marked cleared.
    if redate then
      skey := coalesce(newkey, skey);
      update public.sale_corrections sc set cleared_at = now(), cleared_by = 'REINZ moved the date'
       where sc.cleared_at is null and sc.sale_id is null and sc.prop_key = skey and sc.sold_on = dt
         and exists (select 1 from public.sale_corrections o where o.cleared_at is null and o.sale_id is null and o.prop_key = skey and o.sold_on = r.sold_on and o.field = sc.field);
      update public.sale_corrections sc set sold_on = dt
       where sc.cleared_at is null and sc.prop_key = skey and sc.sold_on = r.sold_on and (sc.sale_id = r.id or sc.sale_id is null);
    end if;
    -- 095 1b: what changed, for the update's message: the library's own value before and after. corrected: Tim's correction stands over it,
    -- so what he and his vendors see has not changed.
    if p_mode = 'import' then
      foreach k in array array['address', 'sold_on', 'price', 'method', 'property_type', 'bedrooms', 'bathrooms', 'living_areas', 'floor_m2', 'land_m2', 'days_to_sell', 'listing_id'] loop
        if to_jsonb(r)->k is distinct from to_jsonb(n)->k then
          flds := flds || jsonb_build_object('field', k, 'from', to_jsonb(r)->k, 'to', to_jsonb(n)->k, 'corrected', exists (select 1 from public.sale_corrections sc where sc.cleared_at is null
            and sc.field = k and (sc.sale_id = r.id or (sc.sale_id is null and sc.prop_key = coalesce(newkey, skey) and sc.sold_on <= n.sold_on))));
        end if;
      end loop;
      if r.photos is distinct from n.photos then flds := flds || jsonb_build_object('field', 'photos', 'from', jsonb_array_length(r.photos), 'to', jsonb_array_length(n.photos), 'corrected', false); end if;
      -- the run named this sale, and REINZ now writes its address or suburb another way: said, never changed (Tim corrects either)
      if p_id is not null and r.addr_key is not null and key is not null and key <> r.addr_key then notes := notes || to_jsonb('REINZ now writes this sale''s address or suburb another way: it was kept as held'::text); end if;
    end if;
  end if;
  -- figures Tim typed on a comparable are his corrections: they win, with the library's own value kept beside them
  if p_mode = 'tim' then
    select to_jsonb(x) into cur from public.sales_library_read('tim', array[r.id]) x;
    for k in select q.key from jsonb_each(inc) q where q.key <> 'sold_on'
               and (added or jsonb_typeof(p->'correct') is distinct from 'array' or p->'correct' ? q.key) loop   -- an edit: only the figures it changed
      if added or cur->k is distinct from inc->k then perform public.sales_correct_set(r.id, k, inc->k, 'Typed on a comparable', who); fixed := true; end if;
    end loop;
  end if;
  return jsonb_build_object('id', r.id, 'added', added, 'changed', ch, 'corrected', fixed, 'notes', notes, 'fields', flds);
end $$;

-- the rows already stored, brought into line. Only the spelling changes: addr_key (the home) and gathered_at stay on every row, no text is
-- queued, no home for sale is marked sold or put back, and no sent appraisal's comparable is touched. Each is checked here, and any
-- difference stops the whole migration. updated_at moves on the sales changed, and their suburb is part of what the nightly DwellHub send
-- compares, so those sales go to DwellHub once more under the one spelling.
do $tidy$
declare k1 text; k2 text; h1 text; h2 text; c1 text; c2 text; t1 bigint; t2 bigint; n1 bigint; n2 bigint; n3 bigint; n4 bigint; n5 bigint; n6 bigint;
begin
  select md5(string_agg(concat_ws('~', id, addr_key, gathered_at, created_at, sold_on, price, address, field_sources), '|' order by id)) into k1 from public.market_sales;
  select md5(string_agg(concat_ws('~', id, status, sale_id, sold_marked_at, addr_key), '|' order by id)) into h1 from public.for_sale_homes;
  select md5(string_agg(c::text, '|' order by c.id)) into c1 from public.appraisal_comps c join public.appraisal_views v on v.id = c.appraisal_id where v.status = 'sent';
  if to_regclass('public.text_log') is not null then select count(*) into t1 from public.text_log; end if;
  update public.market_sales set suburb = public.report_suburb(suburb) where suburb is distinct from public.report_suburb(suburb); get diagnostics n1 = row_count;
  update public.sale_removals set suburb = public.report_suburb(suburb) where suburb is distinct from public.report_suburb(suburb); get diagnostics n2 = row_count;
  update public.for_sale_homes set suburb = public.report_suburb(suburb) where suburb is distinct from public.report_suburb(suburb); get diagnostics n3 = row_count;
  update public.suburb_groups g set suburbs = g.suburbs where exists (select 1 from unnest(g.suburbs) u where u is distinct from public.report_suburb(u)); get diagnostics n4 = row_count;
  update public.sale_corrections set value = to_jsonb(public.report_suburb(value #>> '{}'))
   where field = 'suburb' and jsonb_typeof(value) = 'string' and (value #>> '{}') is distinct from public.report_suburb(value #>> '{}'); get diagnostics n5 = row_count;
  update public.appraisal_comps c set suburb = public.report_suburb(c.suburb) where c.suburb is distinct from public.report_suburb(c.suburb)
     and not exists (select 1 from public.appraisal_views v where v.id = c.appraisal_id and v.status = 'sent'); get diagnostics n6 = row_count;
  select md5(string_agg(concat_ws('~', id, addr_key, gathered_at, created_at, sold_on, price, address, field_sources), '|' order by id)) into k2 from public.market_sales;
  select md5(string_agg(concat_ws('~', id, status, sale_id, sold_marked_at, addr_key), '|' order by id)) into h2 from public.for_sale_homes;
  select md5(string_agg(c::text, '|' order by c.id)) into c2 from public.appraisal_comps c join public.appraisal_views v on v.id = c.appraisal_id where v.status = 'sent';
  if to_regclass('public.text_log') is not null then select count(*) into t2 from public.text_log; end if;
  if k1 is distinct from k2 then raise exception '095 stopped: more than the spelling of a sale would change'; end if;
  if h1 is distinct from h2 then raise exception '095 stopped: a home for sale would change'; end if;
  if c1 is distinct from c2 then raise exception '095 stopped: a sent appraisal would change'; end if;
  if t1 is distinct from t2 then raise exception '095 stopped: a text would be queued'; end if;
  raise notice '095 one spelling: % sales, % removed sales, % homes for sale, % suburb groups, % corrections, % comparables on drafts', n1, n2, n3, n4, n5, n6;
end $tidy$;

-- ═══════════════ 1b. the import: a sale named by its id, a dry run, and what changed ═══════════════

-- sales_file_advert (091, as it goes live just before this), on the one spelling: an advert for "St Clair" finds the sale stored as "Saint Clair"
create or replace function public.sales_file_advert(p jsonb, p_source text, p_at timestamptz) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.market_sales; hit boolean := false; ad text; sub text; addr text; dt date; pr integer; lid text; src text; at_ timestamptz; prev timestamptz; key text;
  exact uuid[] := '{}'; b public.market_sales;
begin
  if p is null or jsonb_typeof(p) <> 'object' then raise exception 'not a sale'; end if;
  ad := public.appraisal_pack_text(p->'ad_text', 8000);
  if ad is null then raise exception 'there is no advert in it'; end if;
  sub := btrim(regexp_replace(coalesce(public.appraisal_pack_text(p->'suburb', 100), ''), '\s+', ' ', 'g'));
  addr := btrim(regexp_replace(coalesce(public.appraisal_pack_text(p->'address', 300), ''), '\s+', ' ', 'g'));
  dt := public.appraisal_pack_date(p->'sold_on', 'sold_on'); pr := public.appraisal_pack_num(p->'price', 1, 999999999, 'price')::integer;
  lid := public.appraisal_pack_text(p->'listing_id', 200);
  src := coalesce(lower(public.appraisal_pack_text(p->'source', 20)), p_source, 'reinz');
  if src not in ('reinz', 'relab', 'listing', 'tim', 'other') then raise exception 'unknown source %', src; end if;
  at_ := coalesce(public.appraisal_pack_ts(p->'gathered_at'), p_at, now());
  -- by listing number, the same sale only (062's rule: a resale under the same number is another sale)
  if lid is not null then select * into r from public.market_sales where listing_id = lid;
    hit := found and (dt is null or abs(r.sold_on - dt) <= 7 or (pr is not null and r.price = pr and abs(r.sold_on - dt) <= 90)); end if;
  -- the sales with exactly this address, date and price
  if addr <> '' and sub <> '' and dt is not null and pr is not null then
    key := public.sales_addr_key(addr, sub);
    select coalesce(array_agg(ms.id), '{}') into exact from public.market_sales ms where ms.sold_on = dt and ms.price = pr and (case when key is not null then ms.addr_key = key
      else ms.addr_key is null and lower(ms.address) = lower(addr) and lower(public.report_suburb(ms.suburb)) = lower(public.report_suburb(sub)) end);
  end if;
  -- the number names one sale and the rest exactly names another: which it belongs to can't be told, so neither is touched. An earlier sale
  -- of the same home under the same number is not a second answer (062's rule again)
  if r.id is not null and cardinality(exact) > 0 and not (r.id = any (exact)) then
    select * into b from public.market_sales where id = exact[1];
    if hit or (r.addr_key is distinct from b.addr_key) or (r.addr_key is null and lower(r.address) is distinct from lower(b.address)) then
      return jsonb_build_object('id', null, 'changed', false, 'why', 'its listing number is on one stored sale and its address, date and price are another''s, so its advert was not filed'); end if;
  end if;
  -- without its number, by those three, and only when one sale fits
  if not hit and cardinality(exact) > 1 then return jsonb_build_object('id', null, 'changed', false, 'why', 'more than one stored sale has that address, date and price, so its advert was not filed'); end if;
  if not hit and cardinality(exact) = 1 then select * into r from public.market_sales where id = exact[1]; hit := true; end if;
  if not hit then return jsonb_build_object('id', null, 'changed', false, 'why', 'no stored sale has that listing number, or that address, date and price, so its advert was not filed'); end if;
  prev := coalesce((r.field_sources->'ad_text'->>'at')::timestamptz, case when r.ad_text <> '' then r.gathered_at end);
  if prev is not null and at_ < prev then return jsonb_build_object('id', r.id, 'changed', false); end if;   -- a newer reading is already there
  if r.ad_text is distinct from ad or r.field_sources->'ad_text' is distinct from jsonb_build_object('source', src, 'at', at_) then
    update public.market_sales set ad_text = ad, field_sources = field_sources || jsonb_build_object('ad_text', jsonb_build_object('source', src, 'at', at_)) where id = r.id;
  end if;
  return jsonb_build_object('id', r.id, 'changed', r.ad_text is distinct from ad);
end $$;

-- an advert for the stored sale named by its id. As 091's sales_file_advert once it has found the sale: the advert, where it was read and when,
-- and nothing else about the sale (not whether it came from a comparable, nor when its figures were gathered). blanks_only never replaces one
create function public.sales_advert_named(p jsonb, p_source text, p_at timestamptz, p_sale uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.market_sales; ad text := public.appraisal_pack_text(p->'ad_text', 8000); src text := coalesce(lower(public.appraisal_pack_text(p->'source', 20)), p_source, 'reinz');
  at_ timestamptz := coalesce(public.appraisal_pack_ts(p->'gathered_at'), p_at, now()); key text; pr integer := public.appraisal_pack_num(p->'price', 1, 999999999, 'price')::integer; prev timestamptz;
begin
  if ad is null then raise exception 'there is no advert in it'; end if;
  if src not in ('reinz', 'relab', 'listing', 'tim', 'other') then raise exception 'unknown source %', src; end if;
  select * into r from public.market_sales where id = p_sale for update;
  if not found then raise exception 'That sale isn''t stored'; end if;
  key := public.sales_addr_key(btrim(regexp_replace(coalesce(public.appraisal_pack_text(p->'address', 300), ''), '\s+', ' ', 'g')), nullif(btrim(regexp_replace(coalesce(public.appraisal_pack_text(p->'suburb', 100), ''), '\s+', ' ', 'g')), ''));
  if r.addr_key is not null and key is not null and key <> r.addr_key and pr is not null and pr <> r.price then   -- as sales_file refuses it
    raise exception 'The address and the price both differ from the sale named, so nothing was changed'; end if;
  prev := coalesce((r.field_sources->'ad_text'->>'at')::timestamptz, case when r.ad_text <> '' then r.gathered_at end);
  if (r.ad_text <> '' and coalesce(p->>'blanks_only', '') = 'true') or at_ < prev then return jsonb_build_object('id', r.id, 'changed', false); end if;
  update public.market_sales set ad_text = ad, field_sources = field_sources || jsonb_build_object('ad_text', jsonb_build_object('source', src, 'at', at_)) where id = r.id;
  return jsonb_build_object('id', r.id, 'changed', r.ad_text is distinct from ad);
end $$;
revoke all on function public.sales_advert_named(jsonb, text, timestamptz, uuid) from public, anon, authenticated;

-- agent_sales_import (091_comparable_adverts.sql, live just before this), with the lines marked 095. Each sale may carry sale_id, blanks_only and looked; the batch may carry
-- dry_run. Each outcome also has fields ([{ field, from, to, corrected }], the library's own values) and, when skipped, why.
create or replace function public.agent_sales_import(p_batch jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s jsonb; i int := 0; d_src text; d_at timestamptz; res jsonb; added int := 0; updated int := 0; same_ int := 0; skipped jsonb := '[]'::jsonb; notes jsonb := '[]'::jsonb;
  ids uuid[] := '{}'; ch uuid[] := '{}'; synced int; outcomes jsonb := '[]'::jsonb;   -- SL2 (062): each sale's outcome, in batch order
  dry boolean := false; sid uuid; seen uuid[] := '{}'; answer jsonb;   -- 095 1b
  only_ads boolean := false; ads int := 0; unmatched jsonb := '[]'::jsonb;   -- 091: entries that carry only an advert
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_batch is null or jsonb_typeof(p_batch) <> 'object' or p_batch->>'format' is distinct from 'mre.sales/1' then raise exception 'That isn''t a sales batch (format mre.sales/1)'; end if;
  if jsonb_typeof(p_batch->'sales') is distinct from 'array' then raise exception 'The batch has no list of sales'; end if;
  if jsonb_array_length(p_batch->'sales') > 5000 then raise exception 'At most 5,000 sales in one batch'; end if;
  d_src := coalesce(lower(public.appraisal_pack_text(p_batch->'source', 20)), 'reinz');
  if d_src not in ('reinz', 'relab', 'listing', 'tim', 'other') then raise exception 'Unknown source %', d_src; end if;
  d_at := coalesce(public.appraisal_pack_ts(p_batch->'gathered_at'), now());
  -- 095: a dry run is asked for in so many words, or refused: a batch meant as one is never filed because of how it was written
  if p_batch ? 'dry_run' then
    if jsonb_typeof(p_batch->'dry_run') <> 'boolean' then raise exception 'dry_run must be true or false'; end if;
    dry := (p_batch->>'dry_run')::boolean;
  end if;
  only_ads := coalesce(lower(p_batch->>'adverts_only'), '') = 'true';
  begin   -- 095: the one path for both. A dry run does all of it, keeps the answer, then undoes everything back to here.
  for s in select value from jsonb_array_elements(p_batch->'sales') loop
    i := i + 1;
    begin
      -- 095: sale_id says which stored sale this is. Not stored, not an id, or given twice: skipped with its reason, never filed as a new sale
      sid := null;
      if jsonb_typeof(s) = 'object' and s ? 'sale_id' then
        if jsonb_typeof(s->'sale_id') <> 'string' or (s->>'sale_id') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then raise exception 'The sale_id isn''t a stored sale''s id'; end if;
        sid := (s->>'sale_id')::uuid;
        if sid = any (seen) then raise exception 'That sale is in this batch twice'; end if;
        seen := seen || sid;
      elsif jsonb_typeof(s) = 'object' and (s ? 'blanks_only' or s ? 'looked') then raise exception 'blanks_only and looked need the sale_id of a stored sale';
      end if;
      if jsonb_typeof(s) = 'object' and s ? 'blanks_only' and jsonb_typeof(s->'blanks_only') <> 'boolean' then raise exception 'blanks_only must be true or false'; end if;
      -- 091: only an advert (the batch says so, or the entry holds nothing else but what names the sale): it goes onto a stored sale,
      -- and one that matches none is reported, never filed as a new sale
      if sid is not null and (only_ads or (public.sales_advert_only(s - 'sale_id' - 'blanks_only') and not jsonb_strip_nulls(s) ?| array['price', 'sold_on', 'listing_id', 'ref', 'address', 'suburb'])) then   -- 095: the sale is named, so there is nothing to match: its advert and nothing else
        res := public.sales_advert_named(s, d_src, d_at, sid);
        if (res->>'changed')::boolean then updated := updated + 1; ads := ads + 1; else same_ := same_ + 1; end if;
        ids := ids || sid; outcomes := outcomes || jsonb_build_object('n', i, 'id', sid, 'added', false, 'changed', (res->>'changed')::boolean, 'fields', '[]'::jsonb); continue;
      elsif only_ads or public.sales_advert_only(s) then
        res := public.sales_file_advert(s, d_src, d_at);
        if res->'id' = 'null'::jsonb then
          skipped := skipped || jsonb_build_object('n', i, 'why', res->>'why'); unmatched := unmatched || to_jsonb(i);
          outcomes := outcomes || jsonb_build_object('n', i, 'skipped', true, 'why', res->>'why'); continue;
        end if;
        if (res->>'changed')::boolean then updated := updated + 1; ads := ads + 1; else same_ := same_ + 1; end if;
        ids := ids || (res->>'id')::uuid; outcomes := outcomes || jsonb_build_object('n', i, 'id', res->'id', 'added', false, 'changed', (res->>'changed')::boolean, 'fields', '[]'::jsonb); continue;
      end if;
      res := public.sales_file(s, d_src, d_at, sid, 'import');
      if (res->>'added')::boolean then added := added + 1; elsif (res->>'changed')::boolean then updated := updated + 1; ch := ch || (res->>'id')::uuid; else same_ := same_ + 1; end if;
      if not (dry and (res->>'added')::boolean) then ids := ids || (res->>'id')::uuid; end if;   -- 095: a dry run's new sale has no id to keep
      if jsonb_array_length(res->'notes') > 0 then notes := notes || jsonb_build_object('n', i, 'notes', res->'notes'); end if;
      outcomes := outcomes || jsonb_build_object('n', i, 'id', case when dry and (res->>'added')::boolean then 'null'::jsonb else res->'id' end, 'added', (res->>'added')::boolean, 'changed', (res->>'changed')::boolean, 'fields', res->'fields');
    exception when others then skipped := skipped || jsonb_build_object('n', i, 'why', sqlerrm); outcomes := outcomes || jsonb_build_object('n', i, 'skipped', true, 'why', sqlerrm);
    end;
  end loop;
  synced := case when cardinality(ch) > 0 then public.sales_sync_comps(ch) else 0 end;
  answer := jsonb_build_object('dry_run', dry, 'added', added, 'updated', updated, 'unchanged', same_, 'skipped', skipped, 'notes', notes, 'ids', to_jsonb(ids), 'comps_updated', synced, 'outcomes', outcomes,
    'adverts', ads, 'unmatched', unmatched);
    if dry then raise exception using errcode = 'DRY95', message = 'a dry run keeps nothing'; end if;
  exception when sqlstate 'DRY95' then null;   -- everything written since the begin above is undone; the answer is kept
  end;
  return answer;
end $$;

-- ═══════════════ 1f. after updates that failed ═══════════════

-- agent_sales_run_start (062_sales_runs.sql, as live), with the line marked 095. An update re-reads this month and last month; when none has finished for
-- longer than that, it starts from the month the last finished one reached, so no month is missed.
create or replace function public.agent_sales_run_start(p_trigger text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs; td date := (now() at time zone 'Pacific/Auckland')::date; tm date; lm date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p_trigger, '') not in ('saturday', 'request', 'hand') then raise exception 'Say how the update started: saturday, request or hand'; end if;
  perform pg_advisory_xact_lock(hashtext('public.sales_runs'));
  perform public.sales_runs_sweep();
  if exists (select 1 from public.sales_runs where status = 'running') then
    raise exception 'An update is already running. Let it finish first (one left running for 3 hours is stopped by itself).';
  end if;
  tm := date_trunc('month', td)::date; lm := (tm - interval '1 month')::date;
  lm := least(lm, coalesce((select max(o.to_month) from public.sales_runs o where o.status = 'finished'), lm));   -- 095
  update public.sales_runs set status = 'running', started_at = now(), from_month = lm, to_month = tm
   where id = (select id from public.sales_runs where status = 'requested' order by created_at limit 1) returning * into r;
  if not found then
    insert into public.sales_runs (trigger, status, started_at, from_month, to_month) values (p_trigger, 'running', now(), lm, tm) returning * into r;
  end if;
  return to_jsonb(r);
end $$;

-- ═══════════════ 1c, 1d. what held sales are still missing ═══════════════
-- the update's list for bathrooms and photos: the newest held sales first, at most p_limit in all. Bathrooms: homes only, none held, none
-- of Tim's. Photos: any sale with none. A sale REINZ was looked at for and had none (field_sources.looked) isn't asked for again, nor is
-- one filed only from a comparable. Each comes as REINZ wrote it (the library's own values), so its row there can be found; months are
-- the months to search; left counts what still waits, these included.
create function public.agent_sales_gaps(p_limit integer default 200) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare res jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_limit is null or p_limit < 1 or p_limit > 500 then raise exception 'Ask for 1 to 500 sales'; end if;
  with c as materialized (select m.id, m.address, m.suburb, m.sold_on, m.price, m.bathrooms, jsonb_array_length(m.photos) photos_n, m.field_sources->'looked' lk
      from public.market_sales m where not m.from_comps and (m.bathrooms is null or jsonb_array_length(m.photos) = 0)),
  r as materialized (select x.id, x.home, x.corrections ? 'bathrooms' cor from public.sales_library_read('tim', (select array_agg(c.id) from c)) x),
  g as (select c.*, (c.bathrooms is null and r.home and not r.cor and not coalesce(c.lk ? 'bathrooms', false)) need_b, (c.photos_n = 0 and not coalesce(c.lk ? 'photos', false)) need_p
      from c join r on r.id = c.id),
  o as (select g.*, row_number() over (order by g.sold_on desc, g.address collate "C", g.id) n from g where g.need_b or g.need_p),
  t as (select * from o where o.n <= p_limit)
  select jsonb_build_object('left', (select jsonb_build_object('sales', count(*), 'bathrooms', count(*) filter (where o.need_b), 'photos', count(*) filter (where o.need_p)) from o),
      'months', (select coalesce(jsonb_agg(q.m order by q.m desc), '[]'::jsonb) from (select distinct to_char(t.sold_on, 'YYYY-MM') m from t) q),
      'sales', (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'address', t.address, 'suburb', t.suburb, 'sold_on', t.sold_on, 'price', t.price,
          'needs', case when t.need_b and t.need_p then '["bathrooms","photos"]'::jsonb when t.need_b then '["bathrooms"]'::jsonb else '["photos"]'::jsonb end) order by t.n), '[]'::jsonb) from t))
    into res;
  return res;
end $$;
revoke all on function public.agent_sales_gaps(integer) from public, anon;
grant execute on function public.agent_sales_gaps(integer) to authenticated;

-- ═══════════════ 13. the advertisement never says how to reach Tim ═══════════════

-- agent_appraisal_send (092_appraisal_sharing.sql, live just before this), with the lines marked 095. The Send page already refuses this (appraisal-core.js adReachProblem, whose
-- words these are); now the send itself does, on what would be sealed, so a page loaded before that check can't send one either
create or replace function public.agent_appraisal_send(p_id uuid, p_recipients text[], p_subject text, p_body text, p_extras jsonb default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.appraisal_views; built jsonb; chain uuid; ver int; sid uuid; mid uuid; em text; nm text; rec jsonb := '[]'::jsonb; ems text[] := '{}'; prob text;
  sealed timestamptz; files jsonb; pths jsonb; missing text;
  nzd date; vd date;   -- 074: today in New Zealand, and the last day this copy is valid
  chg text; sv jsonb; shr public.named_shares; smid uuid; smids uuid[] := '{}'; schg uuid[] := '{}'; sh_id uuid;   -- 092
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into r from public.appraisal_views where id = p_id for update;
  if not found then raise exception 'Appraisal not found'; end if;
  if r.status = 'sent' then raise exception 'This appraisal has already been sent. To change it, make an updated version'; end if;
  if not (r.setup ? 'v') then raise exception 'Only an appraisal written from its set-up page can be sent'; end if;
  if r.property_id is null then raise exception 'This appraisal isn''t on a property file, so there is no one to send it to'; end if;
  if (case when jsonb_typeof(r.fields->'ranges') = 'array' then jsonb_array_length(r.fields->'ranges') else 0 end) = 0 then raise exception 'Add your price range on the set-up page first'; end if;
  if coalesce(array_length(p_recipients, 1), 0) = 0 then raise exception 'Choose who it goes to'; end if;
  if array_length(p_recipients, 1) > 10 then raise exception 'At most 10 people at once'; end if;
  foreach em in array p_recipients loop
    em := lower(btrim(coalesce(em, '')));
    if em = '' or em = any(ems) then continue; end if;
    select nullif(btrim(coalesce(nullif(pp.pref_name, ''), pp.legal_name)), '') into nm from public.property_people pp
     where pp.property_id = r.property_id and pp.role in ('owner', 'contact') and pp.email <> '' and lower(pp.email) = em order by pp.position limit 1;
    if not found then
      select nullif(btrim(pl.contact_name), '') into nm from public.prelistings pl join public.properties p on p.id = pl.property_id
       where pl.property_id = r.property_id and pl.status <> 'closed' and pl.created_at >= coalesce(p.cycle_at, '-infinity'::timestamptz)
         and lower(pl.contact_email) = em order by pl.created_at desc limit 1;
      if not found then raise exception '% isn''t an owner or contact on this property. Add them to the property file first', em; end if;
    end if;
    ems := ems || em; rec := rec || jsonb_strip_nulls(jsonb_build_object('email', em, 'name', nm));
  end loop;
  if jsonb_array_length(rec) = 0 then raise exception 'Choose who it goes to'; end if;
  if length(btrim(coalesce(p_subject, ''))) = 0 then raise exception 'Add a subject'; end if;
  if position('[the appraisal link]' in coalesce(p_body, '')) = 0 then raise exception 'Keep [the appraisal link] in the email: it becomes their link when it goes'; end if;
  prob := public.appraisal_wording_problem(jsonb_build_array(p_subject, p_body));
  if prob <> '' then raise exception 'The email: %', prob; end if;
  if p_body ~ '\[Tim to [^]]*\]' then raise exception 'Fill or delete the marked blanks in the email first'; end if;

  -- 074: how long it is valid for: the date Tim saw on the Send page (p_extras.validUntil, a New Zealand day), or six weeks from today when
  -- the page sent none (a page loaded before this change). One that isn't a real date, isn't after today, or is over 12 months away is
  -- refused, and nothing is sent.
  nzd := (now() at time zone 'Pacific/Auckland')::date;
  vd := nzd + 42;
  if jsonb_typeof(p_extras) = 'object' and p_extras ? 'validUntil' then
    if jsonb_typeof(p_extras->'validUntil') is distinct from 'string' or (p_extras->>'validUntil') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
       or not pg_input_is_valid(p_extras->>'validUntil', 'date') then
      raise exception 'Choose the date this appraisal is valid until';
    end if;
    vd := (p_extras->>'validUntil')::date;
    if vd <= nzd then raise exception 'The valid until date has to be after today. Choose a later date'; end if;
    if vd > (nzd + interval '12 months')::date then raise exception 'The valid until date can be at most 12 months away. Choose an earlier date'; end if;
  end if;

  -- 092: what has changed since the version they have, in Tim's words, checked as the rest of the appraisal's wording is
  if jsonb_typeof(p_extras) = 'object' and p_extras ? 'whatChanged' then
    if jsonb_typeof(p_extras->'whatChanged') is distinct from 'string' then raise exception 'What''s changed couldn''t be read. Type it again'; end if;
    chg := btrim(p_extras->>'whatChanged');
    if length(chg) > 1500 then raise exception 'Keep "What''s changed" under 1,500 characters'; end if;
    prob := public.appraisal_wording_problem(to_jsonb(chg));
    if prob <> '' then raise exception 'What''s changed: %', prob; end if;
    if public.appraisal_contact_problem(chg) then raise exception 'What''s changed holds a link, a phone number or an email, which don''t belong on an appraisal'; end if;
  end if;
  if jsonb_typeof(p_extras) = 'object' and jsonb_typeof(p_extras->'shares') = 'array' then
    if jsonb_array_length(p_extras->'shares') > 20 then raise exception 'That''s too many people at once'; end if;
    for sv in select x from jsonb_array_elements(p_extras->'shares') x loop
      if jsonb_typeof(sv) is distinct from 'string' or not pg_input_is_valid(sv #>> '{}', 'uuid') then raise exception 'Choose again who it is shared with'; end if;
      sh_id := (sv #>> '{}')::uuid;
      if not (sh_id = any (schg)) then schg := schg || sh_id; end if;
    end loop;
  end if;
  perform public.share_hold(public.appraisal_chain_of(r.id));

  built := public.appraisal_snapshot_build(r.id, p_extras);
  built := jsonb_set(built, '{content,valid_until}', to_jsonb(to_char(vd, 'YYYY-MM-DD')));   -- 074: sealed inside the copy; set here and nowhere else
  built := built #- '{content,whats_changed}';   -- 092: likewise
  if coalesce(chg, '') <> '' and exists (select 1 from public.appraisal_snapshots x where x.chain_id = public.appraisal_chain_of(r.id)) then
    built := jsonb_set(built, '{content,whats_changed}', to_jsonb(chg));
  end if;
  -- 095: the contact line in the advertisement being sealed (its title or wording): one switched off or blank isn't in the copy
  if exists (select 1 from jsonb_array_elements(case when jsonb_typeof(built->'content'->'sections') = 'array' then built->'content'->'sections' else '[]'::jsonb end) x
      where x->>'type' = 'home' and position('{{reach}}' in coalesce((x->'ad')::text, '')) > 0) then
    raise exception '%', 'The mockup advertisement holds your contact line ({{reach}}). The advertisement doesn''t say how to reach you. Open Sections, end it with a call to action such as "Contact '
      || coalesce(nullif((regexp_split_to_array(btrim(coalesce(built->'content'->'site'->>'name', '')), '\s+'))[1], ''), 'me') || ', today.", save, then send.';
  end if;
  -- {{reach}} in Tim's wording (the sealed sections, figures and comparables, his ticked "how it compares" among them, or his set-up)
  -- while the contact being sealed has no way to reach him (Call, Text and Email all off): the contact line would come out as nothing,
  -- so the send is refused in the set-up page's own words (appraisal-core.js REACH_OFF), even from a page loaded before a switch went off
  if public.appraisal_reach_off(built->'content'->'site')
     and position('{{reach}}' in jsonb_build_array(built->'content'->'sections', built->'content'->'fields', built->'content'->'comps', r.setup)::text) > 0 then
    raise exception '%', 'Your contact line ({{reach}}) is in your wording, but Call, Text and Email are all switched off. Turn one on in your settings, or take {{reach}} out.';
  end if;
  -- the copy's wording is limited to 2 MB (photos and videos are files, not counted): said plainly, not as the table's check
  if length((built->'content')::text) > 2000000 then
    raise exception 'This appraisal is too long to send (its wording is over 2 MB). Shorten or remove some sections, then send again';
  end if;
  chain := public.appraisal_chain_of(r.id);
  select coalesce(max(version), 0) + 1 into ver from public.appraisal_snapshots where chain_id = chain;
  -- sealed now: each listed file as storage holds it (size and storage's checksum), and the fingerprint over the whole. An empty entry is
  -- never sealed, and a listed file missing from storage stops the send, named, so nothing is sealed that isn't there.
  select coalesce(jsonb_agg(p order by i), '[]'::jsonb) into pths from jsonb_array_elements(built->'paths') with ordinality as e(p, i)
   where coalesce(p->>'bucket', '') <> '' and coalesce(p->>'path', '') <> '';
  select p->>'path' into missing from jsonb_array_elements(pths) p
   where not exists (select 1 from storage.objects o where o.bucket_id = p->>'bucket' and o.name = p->>'path') limit 1;
  if missing is not null then
    raise exception 'A file in this appraisal is missing: %. Upload it again or take it out, then send again', regexp_replace(missing, '^.*/', '');
  end if;
  sealed := now();
  select coalesce(jsonb_agg(jsonb_build_object('bucket', p->>'bucket', 'path', p->>'path', 'size', o.metadata->'size', 'etag', o.metadata->'eTag') order by i), '[]'::jsonb) into files
    from jsonb_array_elements(pths) with ordinality as e(p, i)
    join storage.objects o on o.bucket_id = p->>'bucket' and o.name = p->>'path';
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, paths, recipients, left_out, sent_by, sealed_at, files, seal_sha256)
    values (r.id, chain, r.property_id, ver, built->'content', pths, rec, built->'left_out', coalesce(auth.jwt()->>'email', 'agent'),
      sealed, files, public.appraisal_seal_of(ver, sealed, built->'content', files, rec, coalesce(auth.jwt()->>'email', 'agent')))
    returning id into sid;
  insert into public.appraisal_mail (snapshot_id, to_addr, subject, body, made_by)
    values (sid, ems, btrim(p_subject), p_body, coalesce(auth.jwt()->>'email', 'agent')) returning id into mid;
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail, notified_at, seen_at, seen_by)
    values (sid, chain, r.property_id, 'sent', coalesce(auth.jwt()->>'email', 'agent'), jsonb_build_object('version', ver, 'to', jsonb_array_length(rec)), now(), now(), coalesce(auth.jwt()->>'email', 'agent'));
  -- 092: the live shares ticked: this copy added to what they may open, and an email of their own. One that has stopped, run out, or
  -- belongs to a seller this version wasn't sent to is left as it was. Someone two owners share with gets one email.
  foreach sh_id in array schg loop
    select * into shr from public.named_shares where id = sh_id and kind = 'appraisal' and subject_id = chain and stopped_at is null and expires_at > now() for update;
    if shr.id is null or not public.appraisal_owner_ok(sid, shr.shared_by_email) then continue; end if;
    update public.named_shares set copies = copies || sid where id = shr.id;
    if exists (select 1 from public.appraisal_share_mail m where m.snapshot_id = sid and m.kind = 'updated' and m.to_email = shr.person_email) then continue; end if;
    insert into public.appraisal_share_mail (kind, snapshot_id, share_id, to_email, to_name, made_by)
      values ('updated', sid, shr.id, shr.person_email, shr.person_name, lower(coalesce(auth.jwt()->>'email', 'agent'))) returning id into smid;
    smids := smids || smid;
  end loop;
  -- 'sent' only here, and only for this statement: the setting is put back before anything else in the transaction runs
  perform set_config('app.appraisal_send', 'on', true);
  update public.appraisal_views set status = 'sent' where id = r.id;
  perform set_config('app.appraisal_send', '', true);
  return jsonb_build_object('snapshot_id', sid, 'chain_id', chain, 'version', ver, 'mail_id', mid, 'recipients', rec, 'left_out', built->'left_out',
    'sealed_at', sealed, 'seal_sha256', (select seal_sha256 from public.appraisal_snapshots where id = sid), 'share_mail_ids', to_jsonb(smids));   -- 092
end $$;

-- ═══════════════ 14. a library photo once on a comparable ═══════════════
-- a photo brought from the Sales library is filed under its library name (reinz_<listing>_<picture>.jpg, from sales/reinz/<listing>/
-- <picture>.jpg), so the same name twice on one comparable is the same photo twice: refused, whichever tab was second. The refusal is
-- 23505 and names appraisal_media_library_once, which the page takes as "already there". Tim's own photos are never held to it, nor is
-- the same library photo on another comparable.
create unique index appraisal_media_library_once on public.appraisal_media (comp_id, file_name)
  where comp_id is not null and file_name ~ '^reinz_[0-9]+_[0-9a-f]+\.jpg$';

  perform set_config('request.jwt.claims', agent, true);
  -- ═══ what applying it changed ═══
  select string_agg(p.proname || ':' || coalesce(p.proacl::text, '') || ':' || p.proowner || ':' || p.prosecdef || ':' || p.provolatile::text || ':' || coalesce(p.proconfig::text, '') || ':' || pg_get_function_arguments(p.oid) || ':' || pg_get_function_result(p.oid), ',' order by p.proname)
    into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (touched);
  n := n + 1; if x is distinct from guards then bad := bad || 'A REPLACED FUNCTION LOST ITS GRANTS OR SHAPE; '; end if;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (touched) and p.proname <> all (fresh);
  n := n + 1; if x is distinct from others then bad := bad || 'ANOTHER FUNCTION CHANGED; '; end if;
  n := n + 1; if has_function_privilege('anon', 'public.agent_sales_gaps(integer)', 'execute') or has_function_privilege('anon', 'public.agent_sales_suburb_names(timestamptz)', 'execute')
    or has_function_privilege('authenticated', 'public.suburb_one_spelling()', 'execute') or not has_function_privilege('authenticated', 'public.agent_sales_gaps(integer)', 'execute') then bad := bad || 'GRANTS OF THE NEW FUNCTIONS; '; end if;
  -- ═══ 1a: the rows held ═══
  select md5(string_agg(concat_ws('~', m.id, m.addr_key, m.gathered_at, m.created_at), '|' order by m.id)) into x from public.market_sales m;
  n := n + 1; if x is distinct from key_before then bad := bad || 'A HOME KEY, GATHERED OR FILED TIME CHANGED; '; end if;
  n := n + 1; if exists (select 1 from public.market_sales where suburb is distinct from public.report_suburb(suburb)) or exists (select 1 from public.sale_removals where suburb is distinct from public.report_suburb(suburb))
    or exists (select 1 from public.for_sale_homes where suburb is distinct from public.report_suburb(suburb)) or exists (select 1 from public.suburb_groups g, unnest(g.suburbs) u where u is distinct from public.report_suburb(u))
    or exists (select 1 from public.sale_corrections where field = 'suburb' and jsonb_typeof(value) = 'string' and value #>> '{}' is distinct from public.report_suburb(value #>> '{}')) then bad := bad || 'A ROW HELD KEEPS THE OLD SPELLING; '; end if;
  n := n + 1; if (select suburbs from public.suburb_groups where id = g1) is distinct from array['Saint rbton', 'Rbvale'] then bad := bad || 'GROUP ' || (select suburbs::text from public.suburb_groups where id = g1) || '; '; end if;
  n := n + 1; if (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.appraisal_snapshots q) is distinct from was->>'sealed' then bad := bad || 'A SEALED COPY CHANGED; '; end if;
  n := n + 1; if (select md5(string_agg(to_jsonb(c)::text, '|' order by c.id)) from public.appraisal_comps c join public.appraisal_views v on v.id = c.appraisal_id where v.status = 'sent') is distinct from was->>'sent_comps' then bad := bad || 'A SENT COMPARABLE CHANGED; '; end if;
  n := n + 1; if (select md5(string_agg(concat_ws('~', h.id, h.status, h.sale_id, h.addr_key), '|' order by h.id)) from public.for_sale_homes h) is distinct from was->>'homes' then bad := bad || 'A HOME FOR SALE CHANGED; '; end if;
  n := n + 1; if (select count(*) from public.text_log) <> (was->>'texts')::bigint or (select count(*) from public.market_sales) <> (was->>'sales')::bigint then bad := bad || 'A TEXT OR A SALE APPEARED; '; end if;
  n := n + 1; if (select suburb from public.appraisal_comps where id = c1) <> 'Saint Rbton' then bad := bad || 'THE DRAFT KEEPS THE OLD SPELLING; '; end if;
  -- the one rule, on the same names as the page's own copy of it (tests/data-care.test.js, APPR.oneSuburb)
  select string_agg(public.report_suburb(v), '|' order by o) into x from unnest(array['St Rbton', 'St. Rbton', 'saint  rbton', ' ST Rbton ', 'Rbvale', 'Stadium Rb', 'East St Rbton', '', null]) with ordinality u(v, o);
  n := n + 1; if x is distinct from 'Saint Rbton|Saint Rbton|Saint rbton|Saint Rbton|Rbvale|Stadium Rb|East St Rbton||' then bad := bad || 'THE RULE ' || x || '; '; end if;
  -- ═══ 1a: found, however it is written ═══
  -- each of these reads the whole library. On live that is most of a second a time, so the practice run there says
  -- set_config('rb.short', 'on', true) first: one spelling and two searches instead of four and six. Local runs do them all.
  foreach x in array case when current_setting('rb.short', true) = 'on' then array[' ST.   RBTON '] else array['St Rbton', 'saint rbton', 'ST. RBTON', ' St   Rbton '] end loop
    j := public.appraisal_suburb_sales(x);
    n := n + 1; if jsonb_array_length(j->'rows') <> 4 or lower(j->>'area') <> 'saint rbton and rbvale' then bad := bad || 'SUBURB YEAR FOR ' || x || ': ' || jsonb_array_length(j->'rows') || ' ' || (j->>'area') || '; '; end if;
    n := n + 1; if (public.agent_sales_medians(jsonb_build_object('suburb', x))->'kinds'->'home'->>'n')::int is distinct from 4 then bad := bad || 'MEDIANS FOR ' || x || '; '; end if;
    n := n + 1; if (public.sales_medians(array[lower(x)], td - 100, td)->'kinds'->'home'->>'n')::int is distinct from 3 then bad := bad || 'SALES MEDIANS FOR ' || x || '; '; end if;
  end loop;
  n := n + 1; if (public.agent_sales_medians(jsonb_build_object('group', g1))->'kinds'->'home'->>'n')::int is distinct from 4 then bad := bad || 'GROUP MEDIANS; '; end if;
  n := n + 1; if (public.agent_sales_library(jsonb_build_object('group', g1))->>'total')::int is distinct from 4 then bad := bad || 'LIBRARY GROUP; '; end if;
  for r in select * from (values ('st rbton', 3), ('St. Rbton', 3), ('saint rbton', 3), ('rbdc street st rb', 3), ('1 rbdc street saint rbton', 1), ('rbdc st', 4)) v(q, want) where current_setting('rb.short', true) is distinct from 'on' or v.q in ('St. Rbton', 'rbdc st') loop
    n := n + 1; if (public.agent_sales_library(jsonb_build_object('q', r.q))->>'total')::int is distinct from r.want then bad := bad || 'SEARCH "' || r.q || '" ' || (public.agent_sales_library(jsonb_build_object('q', r.q))->>'total') || '; '; end if;
  end loop;
  j := public.agent_market_sales_review();
  n := n + 1; if (select count(distinct e->>'area') filter (where e->>'suburb' = 'Saint Rbton') from jsonb_array_elements(j->'sales') e) is distinct from 1 then bad := bad || 'MARKET FIGURES AREAS; '; end if;
  n := n + 1; if (public.agent_for_sale_list('{"q":"9 rbdc street st rbton"}')->>'total')::int is distinct from 1 then bad := bad || 'FOR SALE SEARCH; '; end if;
  j := public.agent_for_sale_near(a1);
  n := n + 1; if (select e->>'near' from jsonb_array_elements(j->'rows') e where e->>'id' = h1::text) is distinct from 'suburb' then bad := bad || 'FOR SALE NEAR; '; end if;
  -- ═══ 1a: filed in the one spelling ═══
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(
    jsonb_build_object('address', '6 Rbdc Street', 'suburb', 'st. Rbton', 'sold_on', td - 5, 'price', 810000, 'property_type', 'House'),
    jsonb_build_object('suburb', 'Saint Rbton', 'sold_on', td - 90, 'price', 333000, 'property_type', 'House'),
    jsonb_build_object('suburb', 'St Rbton', 'sold_on', td - 91, 'price', 334000, 'property_type', 'House'),
    jsonb_build_object('suburb', 'Saint Rbton', 'sold_on', td - 91, 'price', 334000, 'bedrooms', 2, 'property_type', 'House'))));
  s5 := (j->'ids'->>0)::uuid;
  n := n + 1; if (select suburb from public.market_sales where id = s5) is distinct from 'Saint Rbton' then bad := bad || 'FILED SPELLING; '; end if;
  n := n + 1; if j->'skipped'->0->>'n' is distinct from '2' or j->'skipped'->0->>'why' not like 'You removed%' then bad := bad || 'REMOVED SALE FILED AGAIN: ' || (j->'skipped')::text || '; '; end if;
  n := n + 1; if (j->>'added')::int <> 2 or (j->>'updated')::int <> 1 then bad := bad || 'NO ADDRESS MATCH: ' || (j->>'added') || ' ' || (j->>'updated') || '; '; end if;
  update public.market_sales set suburb = 'St Rbton' where id = s5;
  n := n + 1; if (select suburb from public.market_sales where id = s5) <> 'Saint Rbton' then bad := bad || 'WRITTEN STRAIGHT IN; '; end if;
  perform public.agent_sale_correct(s4, 'suburb', '"St  Rbton"', 'RB');
  n := n + 1; if (select value from public.sale_corrections where cleared_at is null and field = 'suburb' and prop_key = (select addr_key from public.market_sales where id = s4)) is distinct from '"Saint Rbton"' then bad := bad || 'HIS CORRECTION; '; end if;
  perform public.agent_sale_correct(s4, 'suburb', null);
  update public.for_sale_homes set suburb = 'st rbton' where id = h1;
  n := n + 1; if (select suburb || status from public.for_sale_homes where id = h1) <> 'Saint rbtonfor_sale' then bad := bad || 'FOR SALE ROW; '; end if;
  update public.for_sale_homes set suburb = 'St Rbton' where id = h1;
  -- ═══ 1a: the names to say ═══
  perform public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(
    jsonb_build_object('address', '7 Rbdc Street', 'suburb', 'Mount Rbpeak', 'sold_on', td - 5, 'price', 820000), jsonb_build_object('address', '8 Rbdc Street', 'suburb', 'Mt Rbpeak', 'sold_on', td - 5, 'price', 830000),
    jsonb_build_object('address', '10 Rbdc Street', 'suburb', 'Rb-Vale', 'sold_on', td - 5, 'price', 840000))));
  j := public.agent_sales_suburb_names(now() - interval '1 hour');
  n := n + 1; if not exists (select 1 from jsonb_array_elements(j->'lookalikes') l where l @> '[{"name":"Mount Rbpeak"},{"name":"Mt Rbpeak"}]') or not exists (select 1 from jsonb_array_elements(j->'lookalikes') l where l @> '[{"name":"Rbvale"},{"name":"Rb-Vale"}]')
    or exists (select 1 from jsonb_array_elements(j->'lookalikes') l where l @> '[{"name":"Saint Rbton"}]') then bad := bad || 'LOOKALIKES; '; end if;
  n := n + 1; if not (j->'new_names' @> '[{"name":"Mount Rbpeak"},{"name":"Mt Rbpeak"},{"name":"Rb-Vale"}]') or j->'new_names' @> '[{"name":"Rbvale"}]' or j->'new_names' @> '[{"name":"Saint Rbton"}]' then bad := bad || 'NEW NAMES ' || (j->'new_names')::text || '; '; end if;
  n := n + 1; if jsonb_array_length(public.agent_sales_suburb_names(now() + interval '1 hour')->'new_names') <> 0 then bad := bad || 'NEW NAMES AFTER NOW; '; end if;
  -- ═══ 1b: a sale named by its id ═══
  -- a figure Tim corrected, a note, a photo in storage, and an older reading that must not win
  insert into storage.objects (bucket_id, name, metadata) values ('sales-library', 'sales/reinz/990001/ab01.jpg', '{"mimetype":"image/jpeg","size":"1000"}'), ('sales-library', 'sales/reinz/990001/ab02.jpg', '{"mimetype":"image/jpeg","size":"1000"}');
  update public.market_sales set land_m2 = 12345, days_to_sell = 30, method = 'Auction', gathered_at = mid_at where id = s1;
  perform public.agent_sale_correct(s1, 'bedrooms', '4', 'RB four');
  perform public.agent_sale_correct(s1, 'price', '505000', 'RB price');
  perform public.agent_property_note_add(s1, 'RB note.', 'private');
  j := public.agent_comp_from_sale(a1, s1); c3 := (select id from public.appraisal_comps where appraisal_id = a1 and sale_id = s1);
  -- the dry run: everything said, nothing left
  select md5(string_agg(to_jsonb(m)::text, '|' order by m.id)) || (select md5(coalesce(string_agg(to_jsonb(c)::text, '|' order by c.id), '')) from public.sale_corrections c) || (select md5(string_agg(to_jsonb(c)::text, '|' order by c.id)) from public.appraisal_comps c)
     || (select md5(string_agg(to_jsonb(h)::text, '|' order by h.id)) from public.for_sale_homes h) || (select count(*)::text from public.text_log) || (select md5(coalesce(string_agg(built_at::text, ''), '')) from public.report_cache) into x from public.market_sales m;
  f := jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('sale_id', s1, 'address', '1 Rbdc Street', 'suburb', 'St Rbton', 'sold_on', td - 38, 'price', 510000, 'bedrooms', 2, 'land_m2', 12300, 'days_to_sell', null, 'method', ''),
    jsonb_build_object('sale_id', gen_random_uuid(), 'address', '11 Rbdc Street', 'suburb', 'St Rbton', 'sold_on', td - 3, 'price', 610000),
    jsonb_build_object('sale_id', null, 'address', '12 Rbdc Street', 'suburb', 'St Rbton', 'sold_on', td - 3, 'price', 620000),
    jsonb_build_object('sale_id', 'not an id', 'address', '13 Rbdc Street', 'suburb', 'St Rbton', 'sold_on', td - 3, 'price', 630000),
    jsonb_build_object('sale_id', s1, 'price', 1),
    jsonb_build_object('address', '14 Rbdc Street', 'suburb', 'St Rbton', 'sold_on', td - 3, 'price', 640000)));
  j := public.agent_sales_import(f || '{"dry_run":true}');
  n := n + 1; if (select md5(string_agg(to_jsonb(m)::text, '|' order by m.id)) || (select md5(coalesce(string_agg(to_jsonb(c)::text, '|' order by c.id), '')) from public.sale_corrections c) || (select md5(string_agg(to_jsonb(c)::text, '|' order by c.id)) from public.appraisal_comps c)
     || (select md5(string_agg(to_jsonb(h)::text, '|' order by h.id)) from public.for_sale_homes h) || (select count(*)::text from public.text_log) || (select md5(coalesce(string_agg(built_at::text, ''), '')) from public.report_cache) from public.market_sales m) is distinct from x then bad := bad || 'THE DRY RUN LEFT SOMETHING; '; end if;
  n := n + 1; if not (j @> '{"dry_run":true,"added":1,"updated":1,"unchanged":0}') or jsonb_array_length(j->'skipped') <> 4 or jsonb_array_length(j->'ids') <> 1 or j->'outcomes'->5->'id' <> 'null'::jsonb then bad := bad || 'DRY RUN ANSWER ' || j::text || '; '; end if;
  n := n + 1; if (select string_agg(e->>'why', '|' order by (e->>'n')::int) from jsonb_array_elements(j->'skipped') e) is distinct from 'That sale isn''t stored|The sale_id isn''t a stored sale''s id|The sale_id isn''t a stored sale''s id|That sale is in this batch twice' then bad := bad || 'REASONS ' || (j->'skipped')::text || '; '; end if;
  n := n + 1; if j->'outcomes'->0->'fields' is distinct from jsonb_build_array(jsonb_build_object('field', 'sold_on', 'from', td - 40, 'to', td - 38, 'corrected', false),
    jsonb_build_object('field', 'price', 'from', 500000, 'to', 510000, 'corrected', true), jsonb_build_object('field', 'bedrooms', 'from', 3, 'to', 2, 'corrected', true)) then bad := bad || 'DRY RUN FIELDS ' || (j->'outcomes'->0)::text || '; '; end if;
  -- the real one says the same, and does it
  b := (select count(*) from public.market_sales); b2 := (select count(*) from public.text_log);
  j2 := public.agent_sales_import(f || '{"dry_run":false}');
  n := n + 1; if j2 - 'ids' - 'outcomes' - 'dry_run' is distinct from j - 'ids' - 'outcomes' - 'dry_run' or j2->'outcomes'->0 is distinct from j->'outcomes'->0 or (j2->>'dry_run')::boolean then bad := bad || 'REAL AND DRY DIFFER; '; end if;
  n := n + 1; if (select count(*) from public.market_sales) <> b + 1 or (select count(*) from public.text_log) <> b2 then bad := bad || 'FILED AS NEW; '; end if;
  select * into r from public.market_sales where id = s1;
  n := n + 1; if (r.sold_on, r.price, r.bedrooms, r.land_m2, r.days_to_sell, r.method, r.suburb, r.address) is distinct from (td - 38, 510000, 2, 12345::numeric, 30, 'Auction'::text, 'Saint Rbton'::text, '1 Rbdc Street'::text) then bad := bad || 'THE HELD SALE ' || to_jsonb(r)::text || '; '; end if;
  n := n + 1; if r.created_at <> old_at or r.addr_key <> '1 rbdc st|st rbton' or r.gathered_at < now() - interval '1 minute' then bad := bad || 'ID OR FILED TIME MOVED; '; end if;
  select * into r from public.sales_library_read('tim', array[s1]);
  n := n + 1; if (r.price, r.bedrooms, jsonb_array_length(r.notes)) is distinct from (505000, 4, 1) then bad := bad || 'HIS CORRECTIONS OR NOTE DID NOT COME ACROSS; '; end if;
  n := n + 1; if exists (select 1 from public.sale_corrections where cleared_at is null and prop_key = '1 rbdc st|st rbton' and sold_on <> td - 38) then bad := bad || 'A CORRECTION STAYED ON THE OLD DATE; '; end if;
  n := n + 1; if (select (price, bedrooms, sold_on) from public.appraisal_comps where id = c3) is distinct from (505000, 4, td - 38) then bad := bad || 'THE DRAFT DID NOT FOLLOW; '; end if;
  n := n + 1; if (select md5(string_agg(to_jsonb(c)::text, '|' order by c.id)) from public.appraisal_comps c join public.appraisal_views v on v.id = c.appraisal_id where v.status = 'sent') is distinct from was->>'sent_comps' then bad := bad || 'THE SENT ONE FOLLOWED; '; end if;
  -- the same again: nothing to change
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(f->'sales'->0)));
  n := n + 1; if (j->>'unchanged')::int <> 1 or j->'outcomes'->0->'fields' <> '[]'::jsonb then bad := bad || 'THE SAME AGAIN ' || j::text || '; '; end if;
  -- an older reading changes nothing, its date included
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'gathered_at', now() - interval '3 days', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s1, 'sold_on', td - 20, 'price', 1000))));
  n := n + 1; if (j->>'unchanged')::int <> 1 then bad := bad || 'AN OLDER READING WON; '; end if;
  -- without the id the date never moves (the same price within 90 days, by its listing number, as before)
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('listing_id', 'RBDC-1', 'address', '1 Rbdc Street', 'suburb', 'St Rbton', 'sold_on', td - 30, 'price', 510000))));
  n := n + 1; if (j->>'added')::int <> 0 or (select sold_on from public.market_sales where id = s1) <> td - 38 then bad := bad || 'THE DATE MOVED WITH NO ID; '; end if;
  -- land: a figure that no longer agrees is taken, and one under a hectare is exact
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s1, 'land_m2', 12400))));
  n := n + 1; if (select land_m2 from public.market_sales where id = s1) <> 12400 then bad := bad || 'A NEW LAND FIGURE WAS NOT TAKEN; '; end if;
  update public.market_sales set land_m2 = 712 where id = s1;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s1, 'land_m2', 700))));
  n := n + 1; if (select land_m2 from public.market_sales where id = s1) <> 700 then bad := bad || 'A SMALL SECTION WAS HELD BACK; '; end if;
  -- another stored sale already has that home and date: refused, and nothing on this one changes
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, property_type, source, gathered_at, created_at) values ('Saint Rbton', td - 300, 300000, '1 Rbdc Street', 3, 'House', 'reinz', old_at, old_at) returning id into s6;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s6, 'sold_on', td - 38, 'price', 301000))));
  n := n + 1; if j->'skipped'->0->>'why' not like 'Another sale of that home%' or (select price from public.market_sales where id = s6) <> 300000 then bad := bad || 'A DOUBLE WAS MADE ' || j::text || '; '; end if;
  -- nor the date Tim gave the other one
  perform public.agent_sale_correct(s1, 'sold_on', to_jsonb(td - 35), 'RB date');
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s6, 'sold_on', td - 35))));
  n := n + 1; if j->'skipped'->0->>'why' not like 'Another sale of that home%' then bad := bad || 'HIS DATE WAS DOUBLED; '; end if;
  perform public.agent_sale_correct(s1, 'sold_on', null);
  -- a correction left on the new date by a sale since removed gives way to this sale's own, and is kept as cleared
  insert into public.sale_corrections (prop_key, sold_on, field, value, set_by) values ('1 rbdc st|st rbton', td - 31, 'bedrooms', '9', 'rb'), ('1 rbdc st|st rbton', td - 31, 'floor_m2', '99', 'rb');
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s1, 'sold_on', td - 31))));
  select * into r from public.sales_library_read('tim', array[s1]);
  n := n + 1; if (r.bedrooms, r.floor_m2, r.sold_on) is distinct from (4, 99::numeric, td - 31) or not exists (select 1 from public.sale_corrections where value = '9' and cleared_by = 'REINZ moved the date') then bad := bad || 'THE LEFT CORRECTION; '; end if;
  -- the earlier sale of the same home (s6) still shows its own figures
  select * into r from public.sales_library_read('tim', array[s6]);
  n := n + 1; if r.bedrooms <> 3 then bad := bad || 'AN EARLIER SALE TOOK THE CORRECTION; '; end if;
  -- REINZ writes the address another way: kept as held, and said
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s1, 'address', '1A Rbdc Street', 'suburb', 'Rbvale'))));
  n := n + 1; if j->'notes'->0->'notes'->>0 not like 'REINZ now writes%' or (select address || suburb from public.market_sales where id = s1) <> '1 Rbdc StreetSaint Rbton' then bad := bad || 'ADDRESS ' || j::text || '; '; end if;
  -- another home's address and another price as well: a wrong match, so nothing changes; the same address with a new price still goes in
  x := (select to_jsonb(m)::text from public.market_sales m where m.id = s1);
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s1, 'address', '1 Rbdc Street', 'suburb', 'Rbvale', 'price', 777000, 'bedrooms', 9))));
  n := n + 1; if j->'skipped'->0->>'why' is distinct from 'The address and the price both differ from the sale named, so nothing was changed' or (j->>'updated')::int <> 0 or (select to_jsonb(m)::text from public.market_sales m where m.id = s1) is distinct from x then bad := bad || 'A WRONG MATCH WENT IN ' || j::text || '; '; end if;
  -- a batch meant as a dry run is never filed for the way it was written
  foreach x in array array['"true"', '1', 'null'] loop
    n := n + 1; begin perform public.agent_sales_import(('{"format":"mre.sales/1","sales":[],"dry_run":' || x || '}')::jsonb); bad := bad || 'DRY_RUN ' || x || ' TAKEN; '; exception when others then if sqlerrm <> 'dry_run must be true or false' then bad := bad || sqlerrm || '; '; end if; end;
  end loop;
  -- a home for sale: the moved date marks it sold when it now fits, as any date change does
  update public.for_sale_homes set address = '3 Rbdc Street', listed_on = td - 59 where id = h1;
  n := n + 1; if (select status from public.for_sale_homes where id = h1) <> 'for_sale' then bad := bad || 'SOLD TOO SOON; '; end if;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'dry_run', true, 'sales', jsonb_build_array(jsonb_build_object('sale_id', s3, 'sold_on', td - 20))));
  n := n + 1; if (select status from public.for_sale_homes where id = h1) <> 'for_sale' then bad := bad || 'A DRY RUN MARKED A HOME SOLD; '; end if;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s3, 'sold_on', td - 20))));
  n := n + 1; if (select status || (sale_id = s3)::text from public.for_sale_homes where id = h1) is distinct from 'soldtrue' then bad := bad || 'THE HOME DID NOT SELL; '; end if;
  -- the sale texts (only where nobody real is waiting for one, so never on live's own numbers): a sale whose date moved is never texted
  if not exists (select 1 from public.report_texts) then
    update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id;
    insert into public.report_signups (first_name, last_name, email, token_hash, via, net_hash) values ('Robin', 'Reader', 'rb-care-reader@example.com', repeat('a', 64), 'online', repeat('b', 64)) returning id into run;
    insert into public.report_texts (signup_id, kind, status, mobile, mobile_e164, suburb, suburbs, consent_words, consent_at, seen_to, checked_at, proven_at)
      values (run, 'sold', 'checked', '021 000 0099', '+64210000099', 'Saint Rbton', array['Saint Rbton'], 'RB', now(), now() - interval '1 day', now() - interval '2 days', now());
    delete from public.report_cache where true;
    update public.market_sales set created_at = old_at where suburb = 'Saint Rbton';
    insert into public.market_sales (suburb, sold_on, price, address, bedrooms, property_type, source, created_at) values ('Saint Rbton', td - 2, 910000, '15 Rbdc Street', 3, 'House', 'reinz', now() - interval '1 hour') returning id into s6;
    k := (select count(*) from public.text_log);
    j := public.report_texts_run();
    n := n + 1; if jsonb_array_length(j->'texts') <> 1 or (select sale_ids from public.text_log order by created_at desc limit 1) is distinct from array[s6] then bad := bad || 'THE FIRST TEXT ' || j::text || '; '; end if;
    -- the text went; REINZ then moves that sale's date, and another's, and the next day's run comes round
    update public.text_log set status = 'sent', sent_at = now() - interval '21 hours', created_at = created_at - interval '21 hours' where ref_kind = 'report_texts';
    update public.report_texts set seen_to = pending_to, pending_to = null, last_text_at = now() - interval '21 hours' where id = (select id from public.report_texts limit 1);
    j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s6, 'sold_on', td - 1), jsonb_build_object('sale_id', s1, 'sold_on', td - 1, 'price', 520000))));
    n := n + 1; if (j->>'updated')::int <> 2 then bad := bad || 'TWO DATES ' || j::text || '; '; end if;
    delete from public.report_cache where true;
    j := public.report_texts_run();
    n := n + 1; if jsonb_array_length(j->'texts') <> 0 or (select count(*) from public.text_log) <> k + 1 then bad := bad || 'TEXTED AGAIN, OR ABOUT AN OLD SALE ' || j::text || '; '; end if;
    n := n + 1; if (select string_agg(e->>3, ',') from public.report_cache c, jsonb_array_elements(c.rows) e where e->>0 in (s1::text, s6::text)) is distinct from (td - 1) || ',' || (td - 1) then bad := bad || 'THE REPORT DOES NOT SHOW THE NEW DATES; '; end if;
  end if;
  -- ═══ 1f: after updates that failed ═══
  -- (a plain update first: last month and this one; then the last to finish reached four months back, with failures since)
  update public.sales_runs set status = 'failed', finished_at = now() where status in ('running', 'requested');
  k := (select count(*) from public.sales_runs where status = 'finished');
  if k = 0 then insert into public.sales_runs (trigger, status, started_at, finished_at, from_month, to_month) values ('saturday', 'finished', now() - interval '7 days', now() - interval '7 days', lm, tm); end if;
  update public.sales_runs set from_month = lm, to_month = tm where id = (select id from public.sales_runs where status = 'finished' order by finished_at desc limit 1);
  j := public.agent_sales_run_start('hand');
  n := n + 1; if (j->>'from_month')::date <> lm or (j->>'to_month')::date <> tm then bad := bad || 'A PLAIN UPDATE STARTS FROM ' || (j->>'from_month') || '; '; end if;
  perform public.agent_sales_run_fail((j->>'id')::uuid, 'RB failed');
  update public.sales_runs set from_month = (tm - interval '5 months')::date, to_month = (tm - interval '4 months')::date where status = 'finished';
  j := public.agent_sales_run_start('hand');
  n := n + 1; if (j->>'from_month')::date <> (tm - interval '4 months')::date or (j->>'to_month')::date <> tm then bad := bad || 'AFTER FAILURES IT STARTS FROM ' || (j->>'from_month') || '; '; end if;
  j2 := public.agent_sales_run_finish((j->>'id')::uuid, jsonb_build_object('months', jsonb_build_array(jsonb_build_object('month', to_char(tm - interval '4 months', 'YYYY-MM'), 'reinz_total', 5))));
  n := n + 1; if j2->>'status' <> 'finished' then bad := bad || 'IT COULD NOT FINISH; '; end if;
  -- ═══ 1c, 1d: what held sales are missing ═══
  insert into public.market_sales (suburb, sold_on, price, address, property_type, source, bathrooms, photos, from_comps, gathered_at, created_at) values
    ('Rbvale', td + 400, 700001, '21 Rbdc Street', 'House', 'reinz', null, '[]', false, old_at, old_at), ('Rbvale', td + 399, 700002, '22 Rbdc Street', 'House', 'reinz', 2, '[]', false, old_at, old_at),
    ('Rbvale', td + 398, 700003, '23 Rbdc Street', 'Section', 'reinz', null, '[]', false, old_at, old_at), ('Rbvale', td + 397, 700004, '24 Rbdc Street', 'House', 'reinz', null, '[{"path":"sales/reinz/1/a.jpg","position":1}]', false, old_at, old_at),
    ('Rbvale', td + 396, 700005, '25 Rbdc Street', 'House', 'reinz', null, '[]', true, old_at, old_at), ('Rbvale', td + 395, 700006, '26 Rbdc Street', 'House', 'reinz', null, '[{"path":"sales/reinz/1/a.jpg","position":1}]', false, old_at, old_at);
  s1 := (select id from public.market_sales where price = 700001 and address = '21 Rbdc Street'); s2 := (select id from public.market_sales where price = 700004 and address = '24 Rbdc Street');
  s6 := (select id from public.market_sales where price = 700006 and address = '26 Rbdc Street'); perform public.agent_sale_correct(s6, 'bathrooms', '1', 'RB');
  j := public.agent_sales_gaps(4);
  n := n + 1; if (select string_agg((e->>'address') || ':' || (e->>'needs'), '|') from jsonb_array_elements(j->'sales') with ordinality q(e, o) where e->>'address' like '2_ Rbdc%') is distinct from '21 Rbdc Street:["bathrooms", "photos"]|22 Rbdc Street:["photos"]|23 Rbdc Street:["photos"]|24 Rbdc Street:["bathrooms"]' then bad := bad || 'GAPS ' || (j->'sales')::text || '; '; end if;
  n := n + 1; if jsonb_array_length(j->'sales') <> 4 or (j->'left'->>'sales')::int < 4 or j->'months'->>0 <> to_char(td + 400, 'YYYY-MM') then bad := bad || 'GAPS COUNTS; '; end if;
  -- blanks only: a blank filled, a figure held left alone, its date and reading time too
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(
    jsonb_build_object('sale_id', s1, 'blanks_only', true, 'sold_on', td, 'price', 5, 'bathrooms', 2, 'looked', jsonb_build_array('bathrooms', 'photos')),
    jsonb_build_object('sale_id', s2, 'blanks_only', true, 'photos', jsonb_build_array(jsonb_build_object('path', 'sales/reinz/990001/ab01.jpg')), 'looked', jsonb_build_array('bathrooms', 'other')))));
  select * into r from public.market_sales where id = s1;
  n := n + 1; if (r.price, r.bathrooms, r.sold_on, r.gathered_at) is distinct from (700001, 2::numeric, td + 400, old_at) or r.field_sources->'looked' ? 'bathrooms' or not (r.field_sources->'looked' ? 'photos') then bad := bad || 'BLANKS ONLY ' || to_jsonb(r)::text || '; '; end if;
  n := n + 1; if j->'outcomes'->0->'fields' is distinct from '[{"to":2,"from":null,"field":"bathrooms","corrected":false}]' or (j->'outcomes'->1->>'changed')::boolean then bad := bad || 'BLANKS ONLY SAID ' || j::text || '; '; end if;
  select * into r from public.market_sales where id = s2;
  n := n + 1; if r.photos->0->>'path' <> 'sales/reinz/1/a.jpg' or not (r.field_sources->'looked' ? 'bathrooms') or r.field_sources->'looked' ? 'other' or r.gathered_at <> old_at then bad := bad || 'LOOKED ' || to_jsonb(r)::text || '; '; end if;
  j := public.agent_sales_gaps(4);
  n := n + 1; if exists (select 1 from jsonb_array_elements(j->'sales') e where e->>'id' in (s1::text, s2::text)) then bad := bad || 'ASKED FOR AGAIN; '; end if;
  -- a photo for one that has none
  s2 := (select id from public.market_sales where price = 700002 and address = '22 Rbdc Street');
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s2, 'blanks_only', true, 'looked', jsonb_build_array('photos'), 'photos_earlier', true,
    'photos', jsonb_build_array(jsonb_build_object('path', 'sales/reinz/990001/ab01.jpg'), jsonb_build_object('path', 'sales/reinz/990001/ab02.jpg'))))));
  select * into r from public.market_sales where id = s2;
  n := n + 1; if jsonb_array_length(r.photos) <> 2 or not r.photos_earlier or r.field_sources ? 'looked' then bad := bad || 'PHOTOS FOR ONE WITH NONE; '; end if;
  -- the two flags need the id, or the row could be filed as a new sale
  b := (select count(*) from public.market_sales);
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('address', '27 Rbdc Street', 'suburb', 'Rbvale', 'sold_on', td, 'price', 5, 'blanks_only', true),
    jsonb_build_object('address', '27 Rbdc Street', 'suburb', 'Rbvale', 'sold_on', td, 'price', 5, 'looked', jsonb_build_array('photos')), jsonb_build_object('sale_id', s2, 'blanks_only', 'true', 'price', 5))));
  n := n + 1; if jsonb_array_length(j->'skipped') <> 3 or (select count(*) from public.market_sales) <> b then bad := bad || 'FLAGS WITH NO ID ' || j::text || '; '; end if;
  foreach x in array array['null', '0', '501'] loop
    n := n + 1; begin execute 'select public.agent_sales_gaps(' || x || ')'; bad := bad || 'GAPS TOOK ' || x || '; '; exception when others then if sqlerrm not like 'Ask for%' then bad := bad || sqlerrm || '; '; end if; end;
  end loop;
  -- ═══ 12b: 091's adverts, on top of the one spelling, the named sale and the dry run ═══
  perform public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'gathered_at', mid_at, 'sales', jsonb_build_array(
    jsonb_build_object('address', '61 Rbdc Street', 'suburb', 'St Rbton', 'sold_on', td - 25, 'price', 610000), jsonb_build_object('address', 'Rbdc Farm', 'suburb', 'St Rbton', 'sold_on', td - 26, 'price', 620000))));
  s4 := (select id from public.market_sales where address = '61 Rbdc Street'); s5 := (select id from public.market_sales where address = 'Rbdc Farm'); b := (select count(*) from public.market_sales);
  f := jsonb_build_object('format', 'mre.sales/1', 'adverts_only', true, 'gathered_at', mid_at, 'sales', jsonb_build_array(
    jsonb_build_object('address', '61 Rbdc Street', 'suburb', 'St. Rbton', 'sold_on', td - 25, 'price', 610000, 'bedrooms', 9, 'ad_text', 'RB sixty one.'),
    jsonb_build_object('address', 'Rbdc Farm', 'suburb', 'St Rbton', 'sold_on', td - 26, 'price', 620000, 'ad_text', 'RB the farm.'),
    jsonb_build_object('address', '62 Rbdc Street', 'suburb', 'St Rbton', 'sold_on', td - 25, 'price', 610000, 'ad_text', 'RB nobody''s.')));
  j := public.agent_sales_import(f || '{"dry_run":true}');
  n := n + 1; if (j->>'adverts')::int <> 2 or (j->>'updated')::int <> 2 or j->'unmatched' <> '[3]'::jsonb or exists (select 1 from public.market_sales where id in (s4, s5) and ad_text <> '') then bad := bad || 'ADVERTS DRY ' || j::text || '; '; end if;
  j2 := public.agent_sales_import(f);
  n := n + 1; if j2 - 'dry_run' <> j - 'dry_run' then bad := bad || 'ADVERTS DRY AND REAL DIFFER ' || j2::text || '; '; end if;
  n := n + 1; if (select string_agg(m.ad_text || coalesce(m.bedrooms::text, '-') || m.suburb, ',' order by m.price) from public.market_sales m where m.id in (s4, s5)) <> 'RB sixty one.-Saint Rbton,RB the farm.-Saint Rbton' or (select count(*) from public.market_sales) <> b then bad := bad || 'ADVERTS ONLY; '; end if;
  -- the sale named: marked adverts only it takes its advert and nothing else; an older reading never replaces a newer one
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'adverts_only', true, 'sales', jsonb_build_array(jsonb_build_object('sale_id', s4, 'price', 1, 'bedrooms', 9, 'ad_text', 'RB named.'), jsonb_build_object('sale_id', s5, 'price', 1))));
  select * into r from public.market_sales where id = s4;
  n := n + 1; if r.ad_text <> 'RB named.' or r.price <> 610000 or r.bedrooms is not null or (j->>'adverts')::int <> 1 or jsonb_array_length(j->'skipped') <> 1 then bad := bad || 'ADVERT BY SALE_ID ' || j::text || '; '; end if;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'gathered_at', mid_at, 'sales', jsonb_build_array(jsonb_build_object('sale_id', s4, 'ad_text', 'RB older.'))));
  n := n + 1; if (select ad_text from public.market_sales where id = s4) <> 'RB named.' then bad := bad || 'AN OLDER ADVERT WON; '; end if;
  -- empty figures beside an advert are nothing: it is still an advert alone, and the sale keeps its own figures and dates
  select * into r from public.market_sales where id = s4;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s4, 'price', null, 'suburb', null, 'ad_text', 'RB named again.'))));
  n := n + 1; if (j->>'adverts')::int is distinct from 1 or (select m.ad_text <> 'RB named again.' or m.price <> r.price or m.gathered_at is distinct from r.gathered_at from public.market_sales m where m.id = s4) then bad := bad || 'ADVERT WITH EMPTY FIGURES ' || j::text || '; '; end if;
  update public.market_sales set ad_text = r.ad_text, field_sources = r.field_sources where id = s4;
  -- nothing else about the sale moves (one from a comparable stays out of the figures), another home's advert is refused, and one filed before any advert was read still takes an older one
  update public.market_sales set from_comps = true, ad_text = '', field_sources = field_sources - 'ad_text' where id = s5 returning gathered_at into old_at;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'adverts_only', true, 'gathered_at', mid_at - interval '9 days', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s5, 'ad_text', 'RB read earlier.'),
    jsonb_build_object('sale_id', s4, 'address', '99 Rbdc Street', 'suburb', 'St Rbton', 'price', 5, 'ad_text', 'RB another home.'))));
  select * into r from public.market_sales where id = s5;
  n := n + 1; if r.ad_text <> 'RB read earlier.' or not r.from_comps or r.gathered_at <> old_at or j->'skipped'->0->>'why' not like 'The address and the price both differ%' then bad := bad || 'A NAMED ADVERT DID MORE: ' || j::text || '; '; end if;
  perform public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s5, 'ad_text', 'RB by itself.'))));
  select * into r from public.market_sales where id = s5; n := n + 1; if r.ad_text <> 'RB by itself.' or not r.from_comps or r.gathered_at <> old_at then bad := bad || 'AN ADVERT BY ITSELF DID MORE; '; end if;
  perform public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'adverts_only', true, 'sales', jsonb_build_array(jsonb_build_object('sale_id', s5, 'blanks_only', true, 'ad_text', 'RB over it.'))));
  n := n + 1; if (select ad_text from public.market_sales where id = s5) <> 'RB by itself.' then bad := bad || 'BLANKS ONLY REPLACED AN ADVERT; '; end if;
  perform public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s5, 'price', 625000, 'ad_text', 'RB with its price.'))));
  n := n + 1; if (select price || ad_text from public.market_sales where id = s5) <> '625000RB with its price.' then bad := bad || 'A FIGURE SENT WITH AN ADVERT WAS DROPPED; '; end if;
  -- blanks only: an advert goes on where there is none, and never over one
  update public.market_sales set ad_text = '', field_sources = field_sources - 'ad_text' where id = s5;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s4, 'blanks_only', true, 'ad_text', 'RB over it.', 'bedrooms', 4), jsonb_build_object('sale_id', s5, 'blanks_only', true, 'ad_text', 'RB a blank.'))));
  n := n + 1; if (select ad_text || bedrooms from public.market_sales where id = s4) <> 'RB named.4' or (select ad_text from public.market_sales where id = s5) <> 'RB a blank.' then bad := bad || 'BLANKS ONLY AND ADVERTS ' || j::text || '; '; end if;
  perform public.agent_sale_correct(s4, 'ad_text', '"RB as Tim has it."');
  n := n + 1; if public.sale_advert(s4) <> 'RB as Tim has it.' then bad := bad || 'A CORRECTED ADVERT; '; end if;
  -- ═══ 13: the advertisement never says how to reach Tim ═══
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values
    (pid, 'RB ad', 'RB 5 Rbdc Street, St Rbton', 'draft', '{"v":1}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[]') returning id into a2;
  b := (select count(*) from public.appraisal_snapshots); b2 := (select count(*) from public.appraisal_mail);
  for r in select * from (values ('{"title":"RB home","paras":["Sunny.","Questions, {{reach}}."]}', true), ('{"title":"RB {{reach}}","paras":["Sunny."]}', true), ('{"ticked":false,"title":"RB","paras":["{{reach}}"]}', false), ('{"title":"RB home","paras":["Contact RB, today."]}', false)) v(ad, stops) loop
    update public.appraisal_views set sections = jsonb_build_array(jsonb_build_object('type', 'home', 'stage', 3, 'label', 'RB', 'photos', '[]'::jsonb, 'details', '[]'::jsonb, 'ad', r.ad::jsonb)) where id = a2;
    n := n + 1;
    begin
      perform public.agent_appraisal_send(a2, array['rb-care-owner@example.com'], 'RB subject', E'Hello Robin,\n\n[the appraisal link]\n\nTim');
      if r.stops then bad := bad || 'SENT WITH THE CONTACT LINE IN THE ADVERTISEMENT; '; end if;
      raise exception 'rb undo';
    exception when others then
      if r.stops and sqlerrm !~ '^The mockup advertisement holds your contact line \(\{\{reach\}\}\)\. The advertisement doesn''t say how to reach you\. Open Sections, end it with a call to action such as "Contact [^ ,]+, today\.", save, then send\.$' then bad := bad || 'THE WORDS: ' || sqlerrm || '; ';
      elsif not r.stops and sqlerrm <> 'rb undo' then bad := bad || 'A GOOD ONE WAS REFUSED: ' || sqlerrm || '; '; end if;
    end;
  end loop;
  n := n + 1; if (select count(*) from public.appraisal_snapshots) <> b or (select count(*) from public.appraisal_mail) <> b2 then bad := bad || 'SOMETHING WAS SENT; '; end if;
  -- ═══ 14: a library photo once on a comparable ═══
  c1 := (select id from public.appraisal_comps where appraisal_id = a1 order by position, id limit 1);
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on) values (a1, 7, 'sold', '31 Rbdc Street', 'Rbvale', 500000, td - 40) returning id into c3;
  insert into storage.objects (bucket_id, name, metadata) select 'appraisal-media', 'appraisals/' || a1 || '/comps/' || c || '/rb' || i || '.jpg', '{"mimetype":"image/jpeg","size":"1000"}' from unnest(array[c1, c3]) c, generate_series(1, 8) i;
  insert into public.appraisal_media (appraisal_id, comp_id, path, file_name) values (a1, c1, 'appraisals/' || a1 || '/comps/' || c1 || '/rb1.jpg', 'reinz_990001_ab01.jpg');
  n := n + 1; begin insert into public.appraisal_media (appraisal_id, comp_id, path, file_name) values (a1, c1, 'appraisals/' || a1 || '/comps/' || c1 || '/rb2.jpg', 'reinz_990001_ab01.jpg'); bad := bad || 'THE SAME LIBRARY PHOTO TWICE; ';
    exception when unique_violation then if sqlerrm <> 'duplicate key value violates unique constraint "appraisal_media_library_once"' then bad := bad || 'THE REFUSAL: ' || sqlerrm || '; '; end if; end;
  n := n + 1; begin
    insert into public.appraisal_media (appraisal_id, comp_id, path, file_name) values (a1, c3, 'appraisals/' || a1 || '/comps/' || c3 || '/rb3.jpg', 'reinz_990001_ab01.jpg'), (a1, c1, 'appraisals/' || a1 || '/comps/' || c1 || '/rb4.jpg', 'reinz_990001_ab02.jpg'),
      (a1, c1, 'appraisals/' || a1 || '/comps/' || c1 || '/rb5.jpg', 'IMG_1.jpg'), (a1, c1, 'appraisals/' || a1 || '/comps/' || c1 || '/rb6.jpg', 'IMG_1.jpg'), (a1, null, 'appraisals/' || a1 || '/comps/' || c1 || '/rb7.jpg', 'reinz_990001_ab01.jpg'), (a1, null, 'appraisals/' || a1 || '/comps/' || c1 || '/rb8.jpg', 'reinz_990001_ab01.jpg');
    exception when others then bad := bad || 'A PHOTO THAT IS FINE WAS REFUSED: ' || sqlerrm || '; '; end;
  -- ═══ who may ask ═══
  perform set_config('request.jwt.claims', other, true);
  foreach x in array array['agent_sales_suburb_names()', 'agent_sales_gaps()', 'agent_sales_import(''{"format":"mre.sales/1","sales":[],"dry_run":true}'')'] loop
    n := n + 1; begin execute 'select public.' || x; bad := bad || 'ANSWERED A STRANGER: ' || x || '; '; exception when others then if sqlerrm <> 'Agent only' then bad := bad || 'STRANGER ' || sqlerrm || '; '; end if; end;
  end loop;
  perform set_config('request.jwt.claims', '', true);
  set constraints all immediate;
  raise exception 'ROLLBACK 095: % (nothing kept)', case when bad = '' then 'all ' || n || ' checks passed' else 'PROBLEMS of ' || n || ': ' || bad end;
end $t$;
