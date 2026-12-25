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
