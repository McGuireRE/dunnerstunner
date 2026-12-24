-- Migration 091: how a comparable was advertised (Tim, 24 December 2026; APPRAISALS-BUNDLE-PLAN.md, Part 3).
-- Written and tested on a local stand-in only. Needs 090 first (look 13): the sealing function here is 090's text with one line changed.
-- Before applying: compare appraisal_snapshot_build with 090's as live, and the other functions replaced here with the ones named below.
--
--   market_sales.ad_text       the listing's own words, at most 8,000 characters, '' when none was read. Filed like the sale's other
--                              fields: its source and date in field_sources.ad_text, an older gathering never replaces a newer one, a
--                              batch without it changes nothing, and Tim's correction (sale_corrections, about the sale) wins.
--   an advert-only entry       (the six-month fill) in agent_sales_import: an entry that holds an advert and otherwise only what names
--                              the sale, or any entry of a batch marked "adverts_only": true. It goes onto the stored sale with that
--                              listing number, else the one with exactly that address, date and price. It never adds a sale and touches
--                              no other field; one that matches none (or more than one) is reported in skipped and unmatched.
--   appraisal_comps.ad_hidden  Tim's tick: this advert is not shown to the vendor, so it is never sealed. False by default. The wording
--                              and contact guards at sealing are unchanged.
--   picking a library sale     copies its advert into the comparable's "How it was advertised". From then on it is the comparable's own.
--   dwellhub_link.send_adverts whether the DwellHub send includes adverts. Off by default, and then what is sent is byte for byte as before.
--
-- New: sale_advert, sales_advert_only, sales_file_advert (internal), agent_dwellhub_adverts (Tim).
-- Replaced, only the lines marked or named changed: sales_file, agent_sales_import (062), sales_correct_set, agent_sale_correct,
-- agent_sale_get, agent_comp_from_sale (054), dwellhub_current, agent_dwellhub_status (056), appraisal_snapshot_build (090),
-- agent_appraisal_new_version (067). sales_library_read is unchanged: it returns a fixed list, and the advert is read by sale_advert.
-- No stored row changes; no signed or sealed record, trigger or policy is touched.

alter table public.market_sales add column ad_text text not null default '' constraint market_sales_ad_text_check check (length(ad_text) <= 8000);
alter table public.appraisal_comps add column ad_hidden boolean not null default false;
alter table public.dwellhub_link add column send_adverts boolean not null default false;
comment on column public.market_sales.ad_text is 'How it was advertised: the listing''s own words. Read it with sale_advert(id), which puts Tim''s correction first (091).';
comment on column public.appraisal_comps.ad_hidden is 'Tim''s tick: this advert is not shown to the vendor and is never sealed (091).';
comment on column public.dwellhub_link.send_adverts is 'Whether adverts go to DwellHub with the sales. Off by default (091).';

-- an advert can be corrected, as a fact about the sale (never carried to a later sale of the same home)
alter table public.sale_corrections drop constraint sale_corrections_field_check;
alter table public.sale_corrections add constraint sale_corrections_field_check check (field in ('address', 'suburb', 'sold_on', 'price', 'method', 'bedrooms', 'bathrooms',
  'living_areas', 'floor_m2', 'land_m2', 'days_to_sell', 'listing_id', 'property_type', 'ad_text'));
alter table public.sale_corrections drop constraint sale_corrections_check;
alter table public.sale_corrections add constraint sale_corrections_check check ((field in ('sold_on', 'price', 'method', 'days_to_sell', 'listing_id', 'ad_text')) = (sale_id is not null));

-- ═══════════════ new, internal ═══════════════
-- a sale's advert: Tim's correction if he made one ('' when he cleared it), else what was read
create function public.sale_advert(p_sale uuid) returns text
language sql stable security definer set search_path = public as $$
  select coalesce((select coalesce(sc.value #>> '{}', '') from public.sale_corrections sc where sc.sale_id = p_sale and sc.field = 'ad_text' and sc.cleared_at is null
      order by sc.sold_on desc, sc.set_at desc, sc.id limit 1), (select ms.ad_text from public.market_sales ms where ms.id = p_sale), '')
$$;
-- does an entry hold an advert, and otherwise only what names the sale? A key holding nothing (null, empty text, an empty list) says
-- nothing about the sale, so it doesn't count: such an entry is still only an advert, and never adds a sale.
create function public.sales_advert_only(p jsonb) returns boolean
language plpgsql immutable set search_path = public as $$
begin
  if p is null or jsonb_typeof(p) <> 'object' then return false; end if;
  return public.appraisal_pack_text(p->'ad_text', 8000) is not null
    and not exists (select 1 from jsonb_each(p) e where e.key not in ('listing_id', 'ref', 'address', 'suburb', 'sold_on', 'price', 'source', 'gathered_at', 'ad_text')
      and not (e.value in ('null'::jsonb, '[]'::jsonb, '{}'::jsonb) or (jsonb_typeof(e.value) = 'string' and (e.value #>> '{}') !~ '\S')));
end $$;
-- put an advert on the stored sale it belongs to: { id, changed }, or { id: null, why } when it matches none, or when its
-- listing number and its address, date and price name two different sales (neither is touched). Never adds a sale.
create function public.sales_file_advert(p jsonb, p_source text, p_at timestamptz) returns jsonb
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
      else ms.addr_key is null and lower(ms.address) = lower(addr) and lower(public.ap_suburb_name(ms.suburb)) = lower(public.ap_suburb_name(sub)) end);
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
revoke all on function public.sale_advert(uuid), public.sales_advert_only(jsonb), public.sales_file_advert(jsonb, text, timestamptz) from public, anon, authenticated;

-- ═══════════════ sales_file (062's text, with only the advert added) ═══════════════
create or replace function public.sales_file(p jsonb, p_source text, p_at timestamptz, p_id uuid default null, p_mode text default 'import') returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.market_sales; n public.market_sales; hit boolean := false; sub text; dt date; pr integer; addr text; lid text; ref text; src text; at_ timestamptz;
  inc jsonb; fs jsonb; rj jsonb; k text; prev timestamptz; ch boolean := false; key text; ph jsonb := '[]'::jsonb; e jsonb; pth text; m jsonb; notes jsonb := '[]'::jsonb;
  earlier boolean; la numeric; added boolean := false; cur jsonb; newkey text; fixed boolean := false; who text := left(coalesce(auth.jwt()->>'email', 'agent'), 254);
  same_sale_days constant integer := 7;   -- SL2 (062): a listing number names the same sale only within this many days of its date,
  same_price_days constant integer := 90; -- or, at the same price, within this many (REINZ moved the date)
begin
  if coalesce(p_mode, '') not in ('import', 'comp', 'tim', 'backfill') then raise exception 'unknown way of filing'; end if;
  if p is null or jsonb_typeof(p) <> 'object' then raise exception 'not a sale'; end if;
  sub := btrim(regexp_replace(coalesce(public.appraisal_pack_text(p->'suburb', 100), ''), '\s+', ' ', 'g'));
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
  if p_id is not null then select * into r from public.market_sales where id = p_id; hit := found; if not hit then raise exception 'That sale isn''t stored'; end if; end if;
  -- SL2 (062): a listing number matches only when no date is given, the dates are within same_sale_days, or the price is the same and
  -- the dates are within same_price_days (a resale under the same listing number is a new sale, never an update of the earlier one):
  -- otherwise the source reference, then the address and date
  if not hit and lid is not null then select * into r from public.market_sales where listing_id = lid;
    hit := found and (dt is null or abs(r.sold_on - dt) <= same_sale_days or (pr is not null and r.price = pr and abs(r.sold_on - dt) <= same_price_days)); end if;
  if not hit and ref is not null then select * into r from public.market_sales where source = src and source_ref = ref; hit := found; end if;
  key := case when sub <> '' then public.sales_addr_key(addr, sub) end;
  if not hit and sub <> '' and dt is not null then
    if key is not null then select * into r from public.market_sales where addr_key = key and sold_on = dt order by created_at, id limit 1; hit := found;
    elsif addr = '' and pr is not null then
      select * into r from public.market_sales where address = '' and sold_on = dt and price = pr and lower(public.ap_suburb_name(suburb)) = lower(public.ap_suburb_name(sub))
       order by created_at, id limit 1; hit := found;
    end if;
  end if;
  if not hit then
    if sub = '' or dt is null or pr is null then raise exception 'a sale needs its suburb, sold_on and price'; end if;
    -- a sale Tim removed stays removed, whoever files it (a comparable's lookup or an import), until he lets it back in
    if exists (select 1 from public.sale_removals x where x.restored_at is null and ((lid is not null and x.listing_id = lid and (abs(x.sold_on - dt) <= same_sale_days or (x.price = pr and abs(x.sold_on - dt) <= same_price_days)))   -- SL2 (062): an earlier removed sale never blocks a resale
         or (key is not null and x.addr_key = key and x.sold_on = dt)
         or (key is null and addr = '' and x.address = '' and x.sold_on = dt and x.price = pr and lower(public.ap_suburb_name(x.suburb)) = lower(public.ap_suburb_name(sub))))) then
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
    for k in select q.key from jsonb_each(inc) q where q.key <> 'sold_on' loop   -- the date never changes once set (Tim corrects it)
      if p_mode = 'import' then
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
      if jsonb_array_length(ph) > 0 and at_ >= coalesce((fs->'photos'->>'at')::timestamptz, r.gathered_at) then
        if r.photos is distinct from ph or r.photos_earlier is distinct from earlier then rj := jsonb_set(jsonb_set(rj, '{photos}', ph), '{photos_earlier}', to_jsonb(earlier)); ch := true; end if;
        fs := fs || jsonb_build_object('photos', jsonb_build_object('source', src, 'at', at_));
      end if;
      -- REINZ's own record of a sale first filed from a comparable: it is a market sale now
      if r.from_comps and src = 'reinz' then rj := jsonb_set(rj, '{from_comps}', 'false'::jsonb); ch := true; end if;
    end if;
    n := jsonb_populate_record(null::public.market_sales, rj);
    if ch or fs is distinct from r.field_sources then
      update public.market_sales set address = n.address, price = n.price, method = n.method, bedrooms = n.bedrooms, bathrooms = n.bathrooms,
          living_areas = n.living_areas, floor_m2 = n.floor_m2, land_m2 = n.land_m2, days_to_sell = n.days_to_sell, property_type = n.property_type, listing_id = n.listing_id,
          source_ref = n.source_ref, photos = n.photos, photos_earlier = n.photos_earlier, from_comps = n.from_comps, ad_text = n.ad_text, field_sources = fs,
          gathered_at = case when p_mode = 'import' then greatest(r.gathered_at, at_) else r.gathered_at end
        where id = r.id;
    end if;
    if newkey is not null then
      update public.property_notes set prop_key = newkey where prop_key = 'sale:' || r.id::text;
      update public.sale_corrections set prop_key = newkey where prop_key = 'sale:' || r.id::text;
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
  return jsonb_build_object('id', r.id, 'added', added, 'changed', ch, 'corrected', fixed, 'notes', notes);
end $$;
revoke all on function public.sales_file(jsonb, text, timestamptz, uuid, text) from public, anon, authenticated;

-- ═══════════════ agent_sales_import (062's text, with only the advert-only entries added) ═══════════════
create or replace function public.agent_sales_import(p_batch jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s jsonb; i int := 0; d_src text; d_at timestamptz; res jsonb; added int := 0; updated int := 0; same_ int := 0; skipped jsonb := '[]'::jsonb; notes jsonb := '[]'::jsonb;
  ids uuid[] := '{}'; ch uuid[] := '{}'; synced int; outcomes jsonb := '[]'::jsonb;   -- SL2 (062): each sale's outcome, in batch order
  only_ads boolean := false; ads int := 0; unmatched jsonb := '[]'::jsonb;   -- 091: entries that carry only an advert
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_batch is null or jsonb_typeof(p_batch) <> 'object' or p_batch->>'format' is distinct from 'mre.sales/1' then raise exception 'That isn''t a sales batch (format mre.sales/1)'; end if;
  if jsonb_typeof(p_batch->'sales') is distinct from 'array' then raise exception 'The batch has no list of sales'; end if;
  if jsonb_array_length(p_batch->'sales') > 5000 then raise exception 'At most 5,000 sales in one batch'; end if;
  d_src := coalesce(lower(public.appraisal_pack_text(p_batch->'source', 20)), 'reinz');
  if d_src not in ('reinz', 'relab', 'listing', 'tim', 'other') then raise exception 'Unknown source %', d_src; end if;
  d_at := coalesce(public.appraisal_pack_ts(p_batch->'gathered_at'), now());
  only_ads := coalesce(lower(p_batch->>'adverts_only'), '') = 'true';
  for s in select value from jsonb_array_elements(p_batch->'sales') loop
    i := i + 1;
    begin
      -- 091: only an advert (the batch says so, or the entry holds nothing else but what names the sale): it goes onto a stored sale,
      -- and one that matches none is reported, never filed as a new sale
      if only_ads or public.sales_advert_only(s) then
        res := public.sales_file_advert(s, d_src, d_at);
        if res->'id' = 'null'::jsonb then
          skipped := skipped || jsonb_build_object('n', i, 'why', res->>'why'); unmatched := unmatched || to_jsonb(i);
          outcomes := outcomes || jsonb_build_object('n', i, 'skipped', true); continue;
        end if;
        if (res->>'changed')::boolean then updated := updated + 1; ads := ads + 1; else same_ := same_ + 1; end if;
        ids := ids || (res->>'id')::uuid; outcomes := outcomes || jsonb_build_object('n', i, 'id', res->'id', 'added', false, 'changed', (res->>'changed')::boolean); continue;
      end if;
      res := public.sales_file(s, d_src, d_at, null, 'import');
      if (res->>'added')::boolean then added := added + 1; elsif (res->>'changed')::boolean then updated := updated + 1; ch := ch || (res->>'id')::uuid; else same_ := same_ + 1; end if;
      ids := ids || (res->>'id')::uuid;
      if jsonb_array_length(res->'notes') > 0 then notes := notes || jsonb_build_object('n', i, 'notes', res->'notes'); end if;
      outcomes := outcomes || jsonb_build_object('n', i, 'id', res->'id', 'added', (res->>'added')::boolean, 'changed', (res->>'changed')::boolean);
    exception when others then skipped := skipped || jsonb_build_object('n', i, 'why', sqlerrm); outcomes := outcomes || jsonb_build_object('n', i, 'skipped', true);
    end;
  end loop;
  synced := case when cardinality(ch) > 0 then public.sales_sync_comps(ch) else 0 end;
  return jsonb_build_object('added', added, 'updated', updated, 'unchanged', same_, 'skipped', skipped, 'notes', notes, 'ids', to_jsonb(ids), 'comps_updated', synced, 'outcomes', outcomes,
    'adverts', ads, 'unmatched', unmatched);
end $$;
revoke all on function public.agent_sales_import(jsonb) from public, anon;
grant execute on function public.agent_sales_import(jsonb) to authenticated;

-- ═══════════════ Tim's correction of an advert: about the sale (054's texts, with only the field added) ═══════════════
create or replace function public.sales_correct_set(p_sale uuid, p_field text, p_value jsonb, p_note text, p_who text) returns void
language plpgsql security definer set search_path = public as $$
declare r public.market_sales; k text; ps boolean := p_field in ('sold_on', 'price', 'method', 'days_to_sell', 'listing_id', 'ad_text');
begin
  select * into r from public.market_sales where id = p_sale;
  if not found then raise exception 'That sale isn''t stored'; end if;
  k := coalesce(r.addr_key, 'sale:' || r.id::text);
  update public.sale_corrections set cleared_at = now(), cleared_by = p_who
   where cleared_at is null and field = p_field and ((ps and sale_id = r.id) or (not ps and sale_id is null and prop_key = k and sold_on = r.sold_on));
  if p_value is not null then
    insert into public.sale_corrections (prop_key, sale_id, sold_on, field, value, was, was_source, was_at, note, set_by)
      values (k, case when ps then r.id end, r.sold_on, p_field, p_value, to_jsonb(r)->p_field,
        coalesce(r.field_sources->p_field->>'source', r.source), coalesce((r.field_sources->p_field->>'at')::timestamptz, r.gathered_at), left(coalesce(p_note, ''), 1000), p_who);
  end if;
end $$;
revoke all on function public.sales_correct_set(uuid, text, jsonb, text, text) from public, anon, authenticated;
create or replace function public.agent_sale_correct(p_id uuid, p_field text, p_value jsonb, p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.market_sales; v jsonb; who text := left(coalesce(auth.jwt()->>'email', 'agent'), 254); ids uuid[]; nv numeric;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_field is null or p_field not in ('address', 'suburb', 'sold_on', 'price', 'method', 'bedrooms', 'bathrooms', 'living_areas', 'floor_m2', 'land_m2', 'days_to_sell', 'listing_id', 'property_type', 'ad_text') then
    raise exception 'That field can''t be corrected';
  end if;
  if length(coalesce(p_note, '')) > 1000 then raise exception 'That note is too long'; end if;
  select * into r from public.market_sales where id = p_id;
  if not found then raise exception 'That sale isn''t stored'; end if;
  if p_value is not null then
    if p_field in ('price', 'bedrooms', 'living_areas', 'days_to_sell') then
      nv := public.appraisal_pack_num(p_value, 0, 999999999, 'That');
      if nv is not null and nv <> round(nv) then raise exception 'That must be a whole number'; end if;
    end if;
    v := case
      when p_field = 'address' then to_jsonb(nullif(btrim(regexp_replace(coalesce(public.appraisal_pack_text(p_value, 300), ''), '\s+', ' ', 'g')), ''))
      when p_field = 'suburb' then to_jsonb(public.appraisal_pack_text(p_value, 100))
      when p_field = 'method' then to_jsonb(coalesce(public.appraisal_pack_text(p_value, 100), ''))
      when p_field = 'property_type' then to_jsonb(coalesce(public.appraisal_pack_text(p_value, 60), ''))
      when p_field = 'ad_text' then to_jsonb(coalesce(public.appraisal_pack_text(p_value, 8000), ''))
      when p_field = 'listing_id' then to_jsonb(public.appraisal_pack_text(p_value, 200))
      when p_field = 'sold_on' then to_jsonb(public.appraisal_pack_date(p_value, 'The date sold'))
      when p_field = 'price' then to_jsonb(public.appraisal_pack_num(p_value, 1, 999999999, 'The price')::integer)
      when p_field = 'bedrooms' then to_jsonb(public.appraisal_pack_num(p_value, 0, 50, 'Bedrooms')::integer)
      when p_field = 'bathrooms' then to_jsonb(round(public.appraisal_pack_num(p_value, 0, 50, 'Bathrooms'), 1))
      when p_field = 'living_areas' then to_jsonb(public.appraisal_pack_num(p_value, 0, 9, 'Living areas')::integer)
      when p_field = 'floor_m2' then to_jsonb(round(public.appraisal_pack_num(p_value, 0.1, 99999, 'The floor area'), 1))
      when p_field = 'land_m2' then to_jsonb(round(public.appraisal_pack_num(p_value, 0.1, 99999999, 'The land area'), 1))
      when p_field = 'days_to_sell' then to_jsonb(public.appraisal_pack_num(p_value, 0, 3650, 'Days to sell')::integer)
    end;
    v := coalesce(v, 'null'::jsonb);
    if p_field in ('suburb', 'sold_on', 'price') and v = 'null'::jsonb then raise exception 'A sale always has its suburb, date and price'; end if;
    if p_field = 'address' and v <> 'null'::jsonb and length(v #>> '{}') < 3 then raise exception 'That address is too short'; end if;
  end if;
  perform public.sales_correct_set(r.id, p_field, v, p_note, who);
  -- every sale of this property shows it, and its comparables on appraisals not yet sent follow
  select array_agg(ms.id) into ids from public.market_sales ms where coalesce(ms.addr_key, 'sale:' || ms.id::text) = coalesce(r.addr_key, 'sale:' || r.id::text);
  perform public.sales_sync_comps(coalesce(ids, '{}'));
  return public.agent_sale_get(p_id);
end $$;
revoke all on function public.agent_sale_correct(uuid, text, jsonb, text) from public, anon;
grant execute on function public.agent_sale_correct(uuid, text, jsonb, text) to authenticated;

-- ═══════════════ one sale in full (054's text, with only the advert added) ═══════════════
create or replace function public.agent_sale_get(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare x record; j jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into x from public.sales_library_read('tim', array[p_id]);
  if not found then raise exception 'That sale isn''t stored'; end if;
  j := to_jsonb(x);
  -- 091: how it was advertised (Tim's correction first), and what was read beside it
  j := j || jsonb_build_object('ad_text', public.sale_advert(p_id), 'raw', (j->'raw') || jsonb_build_object('ad_text', (select ms.ad_text from public.market_sales ms where ms.id = p_id)));
  j := j || jsonb_build_object('comps', (select coalesce(jsonb_agg(jsonb_build_object('appraisal_id', c.appraisal_id, 'comp_id', c.id, 'address', v.address, 'status', v.status) order by v.created_at, c.id), '[]'::jsonb)
    from public.appraisal_comps c join public.appraisal_views v on v.id = c.appraisal_id where c.sale_id = p_id));
  return j;
end $$;
revoke all on function public.agent_sale_get(uuid) from public, anon;
grant execute on function public.agent_sale_get(uuid) to authenticated;

-- ═══════════════ a comparable picked from the library brings its advert (054's text, with only that added) ═══════════════
create or replace function public.agent_comp_from_sale(p_appraisal uuid, p_sale uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare a public.appraisal_views; x record; cid uuid; pos int;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into a from public.appraisal_views where id = p_appraisal;
  if not found then raise exception 'Appraisal not found'; end if;
  if a.status = 'sent' then raise exception 'This appraisal has been sent, and a sent copy never changes'; end if;
  select * into x from public.sales_library_read('tim', array[p_sale]);
  if not found then raise exception 'That sale isn''t stored'; end if;
  if length(btrim(coalesce(x.address, ''))) < 3 then raise exception 'That sale has no address, so it can''t be a comparable'; end if;
  select c.id into cid from public.appraisal_comps c where c.appraisal_id = p_appraisal and c.sale_id = p_sale;
  if found then raise exception 'That sale is already a comparable on this appraisal'; end if;
  select coalesce(max(position), 0) + 1 into pos from public.appraisal_comps where appraisal_id = p_appraisal;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, sale_id, source, gathered_at, ad_text)
    values (p_appraisal, pos, 'sold', left(x.address, 300), left(x.suburb, 100), p_sale, x.source, x.gathered_at, public.sale_advert(p_sale)) returning id into cid;
  return jsonb_build_object('id', cid, 'appraisal_id', p_appraisal, 'sale_id', p_sale, 'position', pos);
end $$;
revoke all on function public.agent_comp_from_sale(uuid, uuid) from public, anon;
grant execute on function public.agent_comp_from_sale(uuid, uuid) to authenticated;

-- ═══════════════ the DwellHub send (056's texts, with only the setting added) ═══════════════
create or replace function public.dwellhub_current() returns table (sale_id uuid, rec jsonb, hash text)
language sql stable security definer set search_path = public, pg_temp as $$
  select x.id, x.rec, md5(x.rec::text) from (
    select r.id, jsonb_strip_nulls(jsonb_build_object('id', r.id::text,
        'street_number', (public.dwellhub_addr(r.address))[1], 'street', (public.dwellhub_addr(r.address))[2], 'suburb', btrim(r.suburb),
        'sale_price', r.price, 'sale_date', to_char(r.sold_on, 'YYYY-MM-DD'), 'days_to_sell', r.days_to_sell,
        'category', nullif(btrim(coalesce(r.property_type, '')), ''), 'method', nullif(btrim(coalesce(r.method, '')), ''),
        'bedrooms', r.bedrooms, 'floor_area', r.floor_m2, 'land_area_m2', r.land_m2,
        -- 091: only while Tim's setting is on; off, the key is not there and the fingerprint is the same as before
        'advert', case when (select l.send_adverts from public.dwellhub_link l where l.one) then nullif(btrim(public.sale_advert(r.id)), '') end)) rec
      from public.sales_library_read('export') r
     where r.counts and not r.left_out and r.price >= 1000 and r.sold_on is not null
       and btrim(coalesce(r.suburb, '')) <> '' and (public.dwellhub_addr(r.address))[2] is not null) x
$$;
revoke all on function public.dwellhub_current() from public, anon, authenticated, service_role;
create or replace function public.agent_dwellhub_status() returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare l public.dwellhub_link; w integer; wk integer;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.dwellhub_link where one;
  w := (public.dwellhub_outbox(1, 'all')->>'waiting')::integer;
  wk := (public.dwellhub_outbox(1, 'known')->>'waiting')::integer;
  return jsonb_build_object('status', l.status, 'note', l.note, 'connected_at', l.connected_at, 'connected_by', l.connected_by,
    'full_sent_at', l.full_sent_at, 'refresh_expires_at', l.refresh_expires_at,
    'held', (select count(*) from public.dwellhub_sent s where s.held_hash is not null),
    'waiting', w, 'waiting_known', wk, 'send_adverts', l.send_adverts,
    'library', (select count(*) from public.dwellhub_current()),
    'rejected', coalesce((select jsonb_agg(jsonb_build_object('id', s.sale_id, 'address', ms.address, 'suburb', ms.suburb, 'reason', s.reason) order by s.sent_at desc, s.sale_id)
        from (select x.* from public.dwellhub_sent x where x.status = 'rejected' and exists (select 1 from public.market_sales y where y.id = x.sale_id)
              order by x.sent_at desc limit 50) s join public.market_sales ms on ms.id = s.sale_id), '[]'::jsonb),
    'sends', coalesce((select jsonb_agg(to_jsonb(q) order by q.started_at desc) from (select d.send_id, d.trigger, d.started_at, d.finished_at, d.added, d.changed, d.unchanged,
        d.removed, d.not_found, d.rejected, d.error from public.dwellhub_sends d order by d.started_at desc limit 5) q), '[]'::jsonb));
end $$;
revoke all on function public.agent_dwellhub_status() from public, anon, authenticated, service_role;
grant execute on function public.agent_dwellhub_status() to authenticated;
-- the setting: adverts go to DwellHub too, or not (off until Tim turns it on). A sale already sent goes again by itself when what is sent changes
create function public.agent_dwellhub_adverts(p_on boolean) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_on is null then raise exception 'Say on or off'; end if;
  update public.dwellhub_link set send_adverts = p_on where one;
  return public.agent_dwellhub_status();
end $$;
revoke all on function public.agent_dwellhub_adverts(boolean) from public, anon, authenticated, service_role;
grant execute on function public.agent_dwellhub_adverts(boolean) to authenticated;

-- ═══════════════ sealing (090's text: 066 with look 13, with only the hidden advert added) ═══════════════
create or replace function public.appraisal_snapshot_build(p_id uuid, p_extras jsonb default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r public.appraisal_views; secs jsonb; flds jsonb; comps jsonb := '[]'::jsonb; photos jsonb := '{}'::jsonb; months jsonb := '[]'::jsonb;
  assets jsonb := '{}'::jsonb; home jsonb := '{}'::jsonb; reviews jsonb := '[]'::jsonb; paths jsonb := '[]'::jsonb; left_out jsonb := '[]'::jsonb;
  c record; m record; a record; d record; rv record; x text; prob text; ad text; cmp text; nmax int; ids uuid[]; marea text;
  extras jsonb; sub text; lm date; ssales jsonb; sp jsonb; site jsonb; k text; v jsonb; img text; about jsonb := '{}'::jsonb;
  dclip uuid; cp jsonb; dz jsonb; di int; dom int; dat date;
begin
  select * into r from public.appraisal_views where id = p_id;
  if not found then raise exception 'Appraisal not found'; end if;
  -- the sections: each rebuilt from the keys its type draws (appraisal_section_clean); unknown types and keys never reach a vendor
  select coalesce(jsonb_agg(public.appraisal_section_clean(s) order by i) filter (where public.appraisal_section_clean(s) is not null), '[]'::jsonb) into secs
    from jsonb_array_elements(r.sections) with ordinality as e(s, i);
  -- 043: the headings about the seller (Tim, 30 November 2026): an appraisal written from its set-up before then says "How I would
  -- sell it"; it is sealed with "Recommended marketing method", as its live page draws it (appraisal-core.js RENAMED)
  if coalesce(r.setup->>'v', '') <> '' then
    select coalesce(jsonb_agg(case when s->>'type' = 'heading' and lower(regexp_replace(coalesce(s->>'text', ''), '^\s+|\s+$', '', 'g')) = 'how i would sell it'
        then jsonb_set(s, '{text}', to_jsonb('Recommended marketing method'::text)) else s end order by i), '[]'::jsonb) into secs
      from jsonb_array_elements(secs) with ordinality as e(s, i);
  end if;
  -- 046: the wording about the seller (Tim, 1 December 2026): the words the set-up wrote before then are sealed with the new words, as
  -- the live page draws them (appraisal-core.js REWORDED)
  if coalesce(r.setup->>'v', '') <> '' then
    select coalesce(jsonb_agg(case
        when s->>'type' = 'heading' and lower(regexp_replace(coalesce(s->>'text', ''), '^\s+|\s+$', '', 'g')) = 'my opinion of price'
          then jsonb_set(s, '{text}', to_jsonb('The price opinion'::text))
        when s->>'type' = 'para' and lower(regexp_replace(coalesce(s->>'text', ''), '^\s+|\s+$', '', 'g')) = 'whichever way you choose, you should know how each one works. my recommendation is marked.'
          then jsonb_set(s, '{text}', to_jsonb('Whichever way you choose, you should know how each one works. The recommended method is marked.'::text))
        when s->>'type' = 'list' and jsonb_typeof(s->'items') = 'array' and jsonb_array_length(s->'items') > 0
          then jsonb_set(s, '{items}', (select jsonb_agg(case when jsonb_typeof(it) = 'string' and lower(regexp_replace(it #>> '{}', '^\s+|\s+$', '', 'g')) = 'offers any time: i bring every one to you'
              then to_jsonb('Offers any time: every one is brought to you'::text) else it end order by j) from jsonb_array_elements(s->'items') with ordinality as q(it, j)))
        when s->>'type' = 'home' and lower(regexp_replace(coalesce(s->>'label', ''), '^\s+|\s+$', '', 'g')) = 'a mockup of how your listing could look, to show you how i would present your home. it is not live, and nothing has been advertised.'
          then jsonb_set(s, '{label}', to_jsonb('A mockup of how your listing could look, to show how your home could be presented. It is not live, and nothing has been advertised.'::text))
        else s end order by i), '[]'::jsonb) into secs
      from jsonb_array_elements(secs) with ordinality as e(s, i);
  end if;
  -- 041: an appraisal written from its set-up with no header of its own (and not "Use my own") draws the header library's default clip
  -- (Tim, 30 November 2026: "default to the signal hill aerial one"), as the live page does (appraisal-core.js DEFAULT_HEADER)
  if coalesce(r.setup->>'v', '') <> '' and coalesce(r.setup->>'header', '') <> 'own' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'header') then
    select hc.id into dclip from public.header_clips hc where hc.is_default and hc.archived_at is null limit 1;
    if dclip is not null then
      secs := jsonb_build_array(jsonb_build_object('type', 'header', 'stage', 1, 'src', 'clip', 'clip', dclip::text, 'kind', 'video', 'credit', 'DunedinNZ',
        'focus', jsonb_build_object('x', 50, 'y', 50), 'zoom', 1, 'bright', 1, 'speed', 0.6)) || secs;
    end if;
  end if;
  -- 049: Key documents (Tim, 1 December 2026: "highly important from a compliance standpoint"): an appraisal written from its set-up with
  -- no list of its own gets the standard list (the two Real Estate Authority guides, the sample agency agreement and the marketing
  -- packages), at the end, as the live page draws it (appraisal-core.js docsDefault)
  if coalesce(r.setup->>'v', '') <> '' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'docs') then
    secs := secs || jsonb_build_array(public.appraisal_section_clean(jsonb_build_object('type', 'docs')));
  end if;
  -- 050: the closing panel (Tim, 1 December 2026): an appraisal written from its set-up with none gets the panel with the standard words,
  -- last, as the live page draws it (appraisal-core.js CLOSER)
  if coalesce(r.setup->>'v', '') <> '' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'closer') then
    secs := secs || jsonb_build_array(jsonb_build_object('type', 'closer'));
  end if;
  -- 053: the softer standard blurb (Tim, 2 December 2026): a closing panel still holding the earlier standard blurb word for word takes the
  -- new one; Tim's own words are kept. A copy sealed before (look 8 or 9) is never touched.
  select coalesce(jsonb_agg(case when s->>'type' = 'closer' and btrim(regexp_replace(coalesce(s->>'feeBlurb', ''), '\s+', ' ', 'g')) = public.ap_blurb_old()
      then jsonb_set(s, '{feeBlurb}', to_jsonb(public.ap_blurb_new())) else s end order by i), '[]'::jsonb) into secs
    from jsonb_array_elements(secs) with ordinality as e(s, i);
  -- the figures: each range, the bedrooms wording and the method, nothing else
  flds := jsonb_strip_nulls(jsonb_build_object(
    'ranges', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('key', public.ap_s(q->'key'), 'option', public.ap_s(q->'option'), 'involves', public.ap_s(q->'involves'), 'low', public.ap_n(q->'low'), 'high', public.ap_n(q->'high'))) order by i), '[]'::jsonb)
                 from jsonb_array_elements(case when jsonb_typeof(r.fields->'ranges') = 'array' then r.fields->'ranges' else '[]'::jsonb end) with ordinality as e(q, i) where jsonb_typeof(q) = 'object'),
    'bedrooms', public.ap_s(r.fields->'bedrooms'),
    'method', case when jsonb_typeof(r.fields->'method') = 'object' then jsonb_strip_nulls(jsonb_build_object('name', public.ap_s(r.fields->'method'->'name'), 'key', public.ap_s(r.fields->'method'->'key'), 'text', public.ap_s(r.fields->'method'->'text'))) end));
  -- 046: the recommended method's sentence exactly as the set-up wrote it, with the new words and the rest kept (appraisal-core.js REMETHOD)
  if coalesce(r.setup->>'v', '') <> '' and jsonb_typeof(flds->'method'->'text') = 'string' then
    x := btrim(flds->'method'->>'text');
    if x ~ '^I''d recommend a deadline sale, with offers due (after the [a-z]+ open home|in (week|month) [0-9]+), once the first wave of buyers has been through\.$' then
      x := 'A deadline sale is recommended, ' || substr(x, length('I''d recommend a deadline sale, ') + 1);
    elsif x ~ '^I''d recommend a tender, closing (after the [a-z]+ open home|in (week|month) [0-9]+), once the first wave of buyers has been through\.$' then
      x := 'A tender is recommended, ' || substr(x, length('I''d recommend a tender, ') + 1);
    elsif x ~ '^I''d recommend an auction (after the [a-z]+ open home|in (week|month) [0-9]+), while the first wave of buyers is at its strongest\.$' then
      x := 'An auction is recommended ' || substr(x, length('I''d recommend an auction ') + 1);
    elsif x ~ '^I''d recommend expressions of interest, closing (after the [a-z]+ open home|in (week|month) [0-9]+), so we can work with the best of the buyers on the terms\.$' then
      x := 'Expressions of interest are recommended, ' || substr(x, length('I''d recommend expressions of interest, ') + 1);
    elsif x = 'I''d recommend selling by negotiation, so buyers can make offers as soon as they are ready.' then
      x := 'Selling by negotiation is recommended, so buyers can make offers as soon as they are ready.';
    else x := null; end if;
    if x is not null then flds := jsonb_set(flds, '{method,text}', to_jsonb(x)); end if;
    x := null;
  end if;
  prob := public.appraisal_wording_problem(jsonb_build_array(secs, flds, r.title, r.prepared_for, r.address));
  if prob <> '' then raise exception '%', prob; end if;
  -- no link, phone number or email in the wording (the library header's own link is the photo itself, and the file and photo ids are
  -- references, not wording: an id such as "...-0123-4567-..." would read as a phone number)
  x := public.appraisal_contact_find(jsonb_build_array((select coalesce(jsonb_agg(case when s->>'type' = 'docs' then jsonb_build_object('type', 'docs', 'titles', (select coalesce(jsonb_agg(q->'title'), '[]'::jsonb) from jsonb_array_elements(s->'items') q)) else s - 'url' - 'asset' - 'photos' - 'clip' end), '[]'::jsonb) from jsonb_array_elements(secs) s), flds - 'ranges',
    (select coalesce(jsonb_agg(q - 'key' - 'low' - 'high'), '[]'::jsonb) from jsonb_array_elements(coalesce(flds->'ranges', '[]'::jsonb)) q), r.title, r.prepared_for));
  if x is not null then
    raise exception 'This wording holds a link, a phone number or an email, which don''t belong on an appraisal: "%". Change it on the set-up or sections screen, then send.', left(x, 80);
  end if;

  -- 049: Key documents, frozen as they are now: a standard document by its versioned file on the site, a PDF on the property file by its
  -- path (sealed with the other files), a link as typed. A PDF that is no longer on the file, or can't be shared, is left out and listed.
  for di in 0 .. jsonb_array_length(secs) - 1 loop
    if secs->di->>'type' = 'docs' then
      dz := public.ap_docs_seal(secs->di->'items', r.property_id, p_extras);
      secs := jsonb_set(secs, array[di::text, 'items'], dz->'items');
      paths := paths || (dz->'paths'); left_out := left_out || (dz->'left_out');
    end if;
  end loop;

  -- the shown comparables, the vendor's fields only (never Tim's private note, the source, its link or reference)
  -- 065: sold and for-context homes first, then the homes for sale now (listed), each group in Tim's order (position, created_at, id),
  -- as the page draws them from look 11 ("Recent sales", then "For sale now", numbered straight through)
  for c in select * from public.appraisal_comps where appraisal_id = r.id and shown order by (status = 'listed'), position, created_at, id loop
    prob := public.appraisal_wording_problem(jsonb_build_array(c.address, c.suburb, c.method, c.agency));
    if prob <> '' then raise exception 'The comparable at %: %', c.address, prob; end if;
    x := public.appraisal_contact_find(jsonb_build_array(c.address, c.suburb, c.method, c.agency));
    if x is not null then raise exception 'The comparable at % holds a link, a phone number or an email: "%". Change it on the Comparables screen, then send.', c.address, left(x, 80); end if;
    -- how it compares: Tim's ticked wording only, and it must pass both checks
    cmp := null;
    if c.compare_ticked and btrim(c.compare_text) <> '' then
      prob := public.appraisal_wording_problem(to_jsonb(c.compare_text));
      if prob <> '' then raise exception 'How % compares: %', c.address, prob; end if;
      if public.appraisal_contact_problem(c.compare_text) then
        raise exception 'How % compares holds a link, a phone number or an email. Change it on the Comparables screen, then send.', c.address;
      end if;
      cmp := c.compare_text;
    end if;
    -- another agency's advertisement is a quote: shown only when it passes both checks, otherwise left out and listed for Tim
    ad := null;
    if not c.ad_hidden and btrim(c.ad_text) <> '' then   -- 091: a hidden advert is never sealed
      if public.appraisal_wording_problem(to_jsonb(c.ad_text)) <> '' then
        left_out := left_out || jsonb_build_object('what', 'advertisement', 'comp', c.address, 'why', public.appraisal_wording_problem(to_jsonb(c.ad_text)));
      elsif public.appraisal_contact_problem(c.ad_text) then
        left_out := left_out || jsonb_build_object('what', 'advertisement', 'comp', c.address, 'why', 'It holds a link, a phone number or an email.');
      else ad := c.ad_text; end if;
    end if;
    -- 065: a home for sale carries its days on the market FIXED at sealing, so the copy never changes as days pass: Tim's typed figure,
    -- else from the listing date to the appraisal's date (prepared_on, or today in New Zealand when it has none), never negative; with
    -- the date it was counted to (days_at). Neither known: neither is sealed.
    dom := null; dat := null;
    if c.status = 'listed' then
      dat := coalesce(r.prepared_on, (now() at time zone 'Pacific/Auckland')::date);
      dom := coalesce(c.days_on_market, case when c.listed_on is not null then greatest(0, dat - c.listed_on) end);
      if dom is null then dat := null; end if;
    end if;
    -- 066: where Tim set their home against this one (compare_step, -3 to 3) goes with the wording only: sealed only when the wording
    -- itself is (ticked, not empty, passed both checks) and the step is set, so the tag and the words a vendor reads always go together.
    -- The reason chips Tim tapped (compare_lifted, compare_held) are his alone: never sealed. The key list below is explicit on
    -- purpose, so a column added to appraisal_comps never reaches a vendor by itself; keep it explicit.
    comps := comps || jsonb_strip_nulls(jsonb_build_object('id', c.id, 'position', c.position, 'status', c.status, 'address', c.address,
      'suburb', nullif(c.suburb, ''), 'price', c.price, 'sold_on', c.sold_on, 'listed_on', c.listed_on, 'method', nullif(c.method, ''), 'days_to_sell', c.days_to_sell,
      'days_on_market', dom, 'days_at', dat,
      'bedrooms', c.bedrooms, 'bathrooms', c.bathrooms, 'living_areas', c.living_areas, 'floor_m2', c.floor_m2, 'land_m2', c.land_m2, 'cv', c.cv, 'agency', nullif(c.agency, ''),
      'sold_by_tim', c.sold_by_tim, 'ad_text', ad, 'compare_text', cmp, 'compare_ticked', cmp is not null,
      'compare_step', case when cmp is not null then c.compare_step end, 'ring', c.ring, 'distance_m', c.distance_m, 'shown', true));
    -- its photos, the print photo first
    for m in select * from public.appraisal_media where appraisal_id = r.id and comp_id = c.id order by cover desc, position, created_at, id loop
      photos := jsonb_set(photos, array[c.id::text], coalesce(photos->(c.id::text), '[]'::jsonb) || jsonb_build_object('path', m.path, 'cover', m.cover));
      paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', m.path);
    end loop;
  end loop;

  -- the market report, when Tim switched it on: only the area the report draws and only the months it draws (market-core.js pickArea
  -- and lastYear: Tim's area, else Dunedin, else Dunedin City, else the area with the most months; its latest twelve calendar months).
  -- 064: the months come through market_report_months, the same reader Tim's draft page uses. The stored monthly figures, plus, where a
  -- month has none of its own, the middle half of sales and the price bands worked out from the Sales library's home sales: monthly
  -- totals only, never an individual sale or address.
  if coalesce(r.setup->>'market', '') = 'true' then
    select q.area into marea from (select mm.area, count(*) n from public.market_months mm group by mm.area) q
     order by (lower(btrim(q.area)) = lower(btrim(coalesce(r.setup->>'marketArea', ''))) and btrim(coalesce(r.setup->>'marketArea', '')) <> '') desc,
              (lower(btrim(q.area)) = 'dunedin') desc, (lower(btrim(q.area)) = 'dunedin city') desc, q.n desc, q.area collate "C" asc limit 1;
    if marea is not null then
      select coalesce(jsonb_agg(e order by e->>'month'), '[]'::jsonb) into months
        from jsonb_array_elements(public.market_report_months(marea)) e
       where (e->>'month')::date >= ((select max(x.month) from public.market_months x where x.area = marea) - interval '11 months')::date;
    end if;
  end if;

  -- the header and the video introduction: the files the sections name, frozen by path
  select coalesce(array_agg((s->>'asset')::uuid), '{}') into ids from jsonb_array_elements(secs) s
   where ((s->>'type' = 'header' and s->>'src' = 'asset') or s->>'type' = 'intro') and (s->>'asset') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  for a in select * from public.appraisal_assets where appraisal_id = r.id and id = any(ids) loop
    assets := assets || jsonb_build_object(a.id::text, jsonb_strip_nulls(jsonb_build_object('bucket', a.bucket, 'path', a.path, 'still_path', a.still_path, 'mime', a.mime_type, 'kind', a.kind, 'role', a.role, 'bytes', a.size_bytes)));
    paths := paths || jsonb_build_object('bucket', a.bucket, 'path', a.path);
    if a.still_path is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', a.still_path); end if;
  end loop;
  -- 041: a header from the library: the byte-for-byte copy made at Send in the appraisal's own folder (ap_clip_copy), frozen by path, so
  -- a later change to the library never changes a sent copy. Not copied: left out, and listed for Tim.
  for x in select distinct s->>'clip' from jsonb_array_elements(secs) s
            where s->>'type' = 'header' and s->>'src' = 'clip' and (s->>'clip') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' loop
    cp := public.ap_clip_copy(r.id, x::uuid);
    if cp is null then
      left_out := left_out || jsonb_build_object('what', 'header', 'why', 'The header clip from your library couldn''t be copied into the appraisal.');
    else
      assets := assets || jsonb_build_object(x, jsonb_strip_nulls(jsonb_build_object('bucket', 'appraisal-video', 'path', cp->>'path', 'still_path', cp->>'still_path', 'mime', 'video/mp4', 'kind', 'video', 'role', 'header',
        'bytes', (select hc.size_bytes from public.header_clips hc where hc.id = x::uuid))));
      paths := paths || jsonb_build_object('bucket', 'appraisal-video', 'path', cp->>'path');
      if cp->>'still_path' is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', cp->>'still_path'); end if;
    end if;
  end loop;

  -- the mockup's photos: photos on this property's file, not removed, as chosen in the sections
  select coalesce(array_agg((p #>> '{}')::uuid), '{}') into ids from (select jsonb_array_elements(case when jsonb_typeof(s->'photos') = 'array' then s->'photos' else '[]'::jsonb end) p
      from jsonb_array_elements(secs) s where s->>'type' = 'home') q
   where jsonb_typeof(p) = 'string' and (p #>> '{}') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  for d in select * from public.property_documents where property_id = r.property_id and id = any(ids) and kind = 'Photo' and archived_at is null
             and bucket = 'property-files' and coalesce(mime_type, '') like 'image/%' loop
    home := home || jsonb_build_object(d.id::text, jsonb_strip_nulls(jsonb_build_object('path', d.path, 'room', nullif(d.room, ''))));
    paths := paths || jsonb_build_object('bucket', 'property-files', 'path', d.path);
  end loop;

  -- Tim's ticked Google reviews, newest first, as they are now: a review that fails either check is left out and listed
  if exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'reviews') then
    select greatest(1, least(12, coalesce((select (s->>'max')::int from jsonb_array_elements(secs) s where s->>'type' = 'reviews' and (s->>'max') ~ '^[0-9]{1,2}$' limit 1), 6))) into nmax;
    for rv in select * from public.tim_reviews where ticked and removed_at is null and rating between 1 and 5 order by reviewed_on desc, id loop
      exit when jsonb_array_length(reviews) >= nmax;
      if public.appraisal_wording_problem(jsonb_build_array(rv.body, rv.reviewer)) <> '' or public.appraisal_contact_problem(rv.body) then
        left_out := left_out || jsonb_build_object('what', 'review', 'reviewer', rv.reviewer, 'why', 'It mentions a fee or "as is", or holds a link, a phone number or an email.');
        continue;
      end if;
      reviews := reviews || jsonb_strip_nulls(jsonb_build_object('id', rv.id, 'reviewer', rv.reviewer, 'rating', rv.rating, 'reviewed_on', rv.reviewed_on, 'body', nullif(rv.body, ''),
        'url', case when rv.url ~ '^https://[^[:space:]"''<>]+$' then rv.url end, 'ticked', true));
    end loop;
  end if;

  -- ── what the look (038) also draws, frozen as it was at sending ──
  -- the vendor's own figures for the "Yours" column, only beside shown comparables (the live page works them out only then)
  extras := jsonb_strip_nulls(jsonb_build_object('subject', case when jsonb_array_length(comps) > 0 and jsonb_typeof(p_extras) = 'object' and p_extras ? 'subject'
    then public.ap_subject(p_extras->'subject', coalesce(r.setup->>'showCv', '') = 'true') end));
  -- everything that sold in their suburb in the past year, and in suburbs Tim has joined with it as one (039: appraisal_suburb_sales,
  -- the same function Tim's live page reads through agent_appraisal_suburb_sales, so the sealed copy draws what the live page drew)
  sub := btrim(coalesce(r.setup->>'suburb', ''));
  if public.ap_suburb_name(sub) <> '' then
    extras := extras || jsonb_build_object('suburbSales', public.appraisal_suburb_sales(sub));
  end if;
  -- Tim's About and contact as the public saw it at that moment (038 site_profile_public: off stays off), its drawn fields only, and his
  -- picture and About images from the copies made at Send (a picture not copied is left out, and listed for Tim)
  sp := public.site_profile_public();
  if jsonb_typeof(sp) = 'object' then
    for k, v in select e.key, e.value from jsonb_each(case when jsonb_typeof(sp->'about') = 'object' then sp->'about' else '{}'::jsonb end) as e where e.key in ('tim', 'agency') and jsonb_typeof(e.value) = 'object' loop
      img := public.ap_site_copy(r.id, v->>'image_path');
      if img is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', img);
      elsif coalesce(v->>'image_path', '') <> '' then left_out := left_out || jsonb_build_object('what', 'picture', 'which', 'your About image', 'why', 'It couldn''t be copied into the appraisal.'); end if;
      about := about || jsonb_build_object(k, jsonb_strip_nulls(jsonb_build_object('heading', public.ap_s(v->'heading'), 'body', public.ap_s(v->'body'), 'image', img)));
    end loop;
    img := public.ap_site_copy(r.id, sp->>'photo_path');
    if img is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', img);
    elsif coalesce(sp->>'photo_path', '') <> '' then left_out := left_out || jsonb_build_object('what', 'picture', 'which', 'your profile picture', 'why', 'It couldn''t be copied into the appraisal.'); end if;
    site := jsonb_strip_nulls(jsonb_build_object('name', public.ap_s(sp->'name'), 'licence', public.ap_s(sp->'licence'), 'phone', public.ap_s(sp->'phone'), 'email', public.ap_s(sp->'email'),
      'photo', img, 'about', about,
      'channels', (select coalesce(jsonb_agg(jsonb_build_object('key', ch->>'key', 'value', coalesce(ch->>'value', '')) order by i), '[]'::jsonb)
                     from jsonb_array_elements(case when jsonb_typeof(sp->'channels') = 'array' then sp->'channels' else '[]'::jsonb end) with ordinality as e(ch, i)
                    where jsonb_typeof(ch) = 'object' and ch->>'key' in ('call', 'text', 'email', 'form', 'whatsapp', 'messenger', 'discord', 'telegram', 'signal'))));
    extras := extras || jsonb_build_object('site', site);
  end if;

  return jsonb_build_object('content', jsonb_build_object('v', 1, 'look', 13, 'title', r.title, 'address', r.address, 'prepared_for', r.prepared_for, 'prepared_on', r.prepared_on,
      'kind', r.kind, 'sections', secs, 'fields', flds,
      'setup', jsonb_build_object('v', 1, 'market', coalesce(r.setup->>'market', '') = 'true', 'marketArea', coalesce(r.setup->>'marketArea', '')),
      'comps', comps, 'photos', photos, 'months', months, 'assets', assets, 'homePhotos', home, 'reviews', reviews) || extras,
    'paths', paths, 'left_out', left_out);
end $$;
revoke all on function public.appraisal_snapshot_build(uuid, jsonb) from public, anon, authenticated;

-- ═══════════════ "Make an updated version" (067's text, with only ad_hidden added to the comparables copied) ═══════════════
create or replace function public.agent_appraisal_new_version(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.appraisal_views; chain uuid; newest uuid; nid uuid; ex uuid; c record; cid uuid; cmap jsonb := '[]'::jsonb; media jsonb; assets jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into r from public.appraisal_views where id = p_id;
  if not found then raise exception 'Appraisal not found'; end if;
  if r.status <> 'sent' then raise exception 'Only a sent appraisal is updated this way. This one can still be changed as it is'; end if;
  chain := public.appraisal_chain_of(r.id);
  perform 1 from public.appraisal_views where id = chain for update;   -- one update at a time per chain
  select appraisal_id into newest from public.appraisal_snapshots where chain_id = chain order by version desc limit 1;
  if newest is distinct from r.id then raise exception 'There is a newer version of this appraisal. Update that one'; end if;
  select v.appraisal_id into ex from public.appraisal_versions v join public.appraisal_views a on a.id = v.appraisal_id
   where v.chain_id = chain and a.status <> 'sent' order by v.made_at desc limit 1;
  if ex is not null then return jsonb_build_object('appraisal_id', ex, 'existing', true, 'comps', '[]'::jsonb, 'media', '[]'::jsonb, 'assets', '[]'::jsonb); end if;
  -- the draft never names the sent version's header or video files: they come back as its own once copied (setup.copyPending lists
  -- what is still to copy, so the portal can finish later, and warns before sending while anything is left)
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, sections, fields, setup, kind, private_notes)
    values (r.property_id, r.title, r.address, r.prepared_for, 'draft',
      (select coalesce(jsonb_agg(s order by i), '[]'::jsonb) from jsonb_array_elements(r.sections) with ordinality as e(s, i)
        where not (s->>'type' = 'intro' or (s->>'type' = 'header' and s->>'src' = 'asset'))),
      r.fields,
      (case when jsonb_typeof(r.setup->'headerOpt') = 'object' then jsonb_set(r.setup, '{headerOpt}', (r.setup->'headerOpt') - 'asset') else r.setup end) - 'intro' - 'copyPending'
        || jsonb_build_object('copyPending', jsonb_build_object(
             'media', '[]'::jsonb,
             'assets', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'role', a.role) order by a.created_at), '[]'::jsonb)
                          from public.appraisal_assets a where a.appraisal_id = r.id
                           and ((a.role = 'header' and r.setup->'headerOpt'->>'asset' = a.id::text) or (a.role = 'intro' and r.setup->'intro'->>'asset' = a.id::text))),
             'intro', r.setup->'intro')),
      r.kind, r.private_notes) returning id into nid;
  insert into public.appraisal_versions (appraisal_id, previous_id, chain_id) values (nid, r.id, chain);
  for c in select * from public.appraisal_comps where appraisal_id = r.id order by position, created_at, id loop
    insert into public.appraisal_comps (appraisal_id, position, shown, status, address, suburb, price, sold_on, listed_on, method, days_to_sell, days_on_market, bedrooms, bathrooms, living_areas,
        floor_m2, land_m2, cv, agency, sold_by_tim, ad_text, ad_hidden, compare_text, compare_ticked, compare_step, compare_lifted, compare_held, for_sale_id, sold_seen_at, private_note, ring, distance_m, source, source_ref, source_url, gathered_at, photo_hints)
      values (nid, c.position, c.shown, c.status, c.address, c.suburb, c.price, c.sold_on, c.listed_on, c.method, c.days_to_sell, c.days_on_market, c.bedrooms, c.bathrooms, c.living_areas,
        c.floor_m2, c.land_m2, c.cv, c.agency, c.sold_by_tim, c.ad_text, c.ad_hidden, c.compare_text, c.compare_ticked, c.compare_step, c.compare_lifted, c.compare_held, c.for_sale_id, c.sold_seen_at, c.private_note, c.ring, c.distance_m, c.source, c.source_ref, c.source_url, c.gathered_at, c.photo_hints)
      returning id into cid;
    cmap := cmap || jsonb_build_object('from', c.id, 'to', cid);
  end loop;
  -- the photos still to copy, each with the comparable it now belongs to on the draft
  select coalesce(jsonb_agg(jsonb_build_object('from', m.path, 'comp', (select x->>'to' from jsonb_array_elements(cmap) x where x->>'from' = m.comp_id::text)) order by m.position, m.created_at), '[]'::jsonb)
    into media from public.appraisal_media m where m.appraisal_id = r.id and m.comp_id is not null;
  update public.appraisal_views set setup = jsonb_set(setup, '{copyPending,media}', media) where id = nid;
  select setup->'copyPending'->'assets' into assets from public.appraisal_views where id = nid;
  return jsonb_build_object('appraisal_id', nid, 'existing', false, 'comps', cmap, 'media', media, 'assets', assets);
end $$;
revoke all on function public.agent_appraisal_new_version(uuid) from public, anon;
grant execute on function public.agent_appraisal_new_version(uuid) to authenticated;
