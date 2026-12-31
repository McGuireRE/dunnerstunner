-- 125 (31 December 2026): an area report counts every suburb it names. A report keeps the suburbs chosen when it was saved, but its heading
-- names the whole area they belong to now. So when suburbs were joined as one area later (Pine Hill, Liberton and Dalmore, 31 December 2026),
-- an older report's screen, preview and "Update it" named all three and counted one. Now the sales come from every suburb named, and making or
-- updating the report keeps them all with it. Two functions only (both from 086): no table, column, access rule or stored row changes when this
-- is applied, and copies already made stay exactly as they are. "N sales since" on a report not yet updated still counts only the suburbs its
-- copy covers, so sales the join brings in are never called new. Undo: 125_area_report_joined_undo.sql.
do $x$ begin
  if md5((select prosrc from pg_proc where oid = 'public.area_report_lines(public.area_reports)'::regprocedure)) <> 'bc3de16fbc9bbfeee19f59a280bbf3c0'
     or md5((select prosrc from pg_proc where oid = 'public.agent_area_report_make(uuid)'::regprocedure)) <> '71d87f5a6b43bd779d1b55f060a01478' then
    raise exception 'The area report functions have changed since 125 was written. Bring the new lines in first'; end if;
end $x$;

create or replace function public.area_report_lines(r public.area_reports) returns table (id uuid, address text, suburb text, sold_on date, price integer, bedrooms integer,
  floor_m2 numeric, land_m2 numeric, days integer, kind text, photos jsonb, earlier boolean, picked boolean, ticked boolean)
language plpgsql stable security definer set search_path = public as $$
declare f numeric := public.ql_num(r.subject->'floor_m2'); lo numeric; hi numeric;
begin
  if r.choose_by = 'price' then lo := r.price_low; hi := r.price_high; else lo := f * (100 - r.floor_tol) / 100; hi := f * (100 + r.floor_tol) / 100; end if;
  return query select s.*, y.picked, y.picked and not s.id = any (r.left_out)
    from public.area_report_sales(array(select y from jsonb_array_elements(public.area_report_units(r.suburbs)) u, jsonb_array_elements_text(u->'suburbs') y)) s   -- 125: every suburb it names
    cross join lateral (select coalesce(case when r.choose_by = 'price' then s.price >= lo and s.price <= hi else s.floor_m2 >= lo and s.floor_m2 <= hi end, false) picked) y
    order by s.sold_on desc, s.address collate "C", s.price, s.id;
end $$;

create or replace function public.agent_area_report_make(p_id uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.area_reports; o public.area_reports; b jsonb; v int; sl text; k text; key text; had jsonb; w text[];   -- 125: w
begin
  o := public.area_report_hold(p_id); r := public.area_report_settled(o);
  b := public.area_report_build(r);
  -- 125: the suburbs it names now, kept with it (the ones he chose first, in his order), so what is new since counts them all from here on
  w := r.suburbs || array(select y from jsonb_array_elements(public.area_report_units(r.suburbs)) with ordinality u(x, i), jsonb_array_elements_text(u.x->'suburbs') with ordinality z(y, j)
    where not exists (select 1 from unnest(r.suburbs) q where lower(q) = lower(y)) order by u.i, z.j);
  if cardinality(w) <= 16 then r.suburbs := w; end if;
  if to_jsonb(r) is distinct from to_jsonb(o) then
    update public.area_reports set own_listing = r.own_listing, choose_by = r.choose_by, price_low = r.price_low, price_high = r.price_high, suburbs = r.suburbs where id = r.id;
  end if;
  select coalesce(max(c.version), 0) + 1 into v from public.area_report_copies c where c.report_id = r.id;
  insert into public.area_report_copies (report_id, version, content, media, photos, sale_ids, sha256, made_by)
  values (r.id, v, b->'content', b->'media', b->'photos', array(select x::uuid from jsonb_array_elements_text(b->'sale_ids') x), encode(extensions.digest((b->'content')::text, 'sha256'), 'hex'), left(coalesce(auth.jwt()->>'email', 'agent'), 254));
  if r.token_hash is null then
    sl := lower(translate(coalesce(b->'content'->'subject'->>'short', b->'content'->'areas'->0->>'name', ''), 'āēīōūĀĒĪŌŪ', 'aeiouAEIOU'));
    sl := coalesce(nullif(btrim(left(btrim(regexp_replace(sl, '[^a-z0-9]+', '-', 'g'), '-'), 60), '-'), ''), 'dunedin');
    update public.area_reports set status = 'ready', slug = sl, token_hash = public.report_token_hash(public.area_report_code(r.id)) where id = r.id;
  end if;
  if r.property_id is not null and cardinality(r.typed) > 0 then
    perform public.area_report_take(null, null, r.property_id, null, true);
    had := public.area_report_facts(r.property_id);
    for k, key in values ('bedrooms', 'pBed'), ('floor_m2', 'pFloor'), ('land_m2', 'pLand') loop
      if k = any (r.typed) and r.subject ? k and (not had ? k or (r.gave ? k and had->k = r.gave->k and had->k is distinct from r.subject->k)) then
        perform public.agent_profile_set(r.property_id, key, to_jsonb(r.subject->>k)); r.gave := r.gave || jsonb_build_object(k, r.subject->k);
      end if;
    end loop;
    update public.area_reports set typed = '{}', gave = r.gave where id = r.id;
  end if;
  return public.area_report_state(r.id);
end $$;
