-- Undo for 125: the two functions as 086 left them. A report updated in between keeps the suburbs saved with it, which 086 reads correctly.
do $x$ begin
  if md5((select prosrc from pg_proc where oid = 'public.area_report_lines(public.area_reports)'::regprocedure)) <> '5599188101157f5d63a9168b7774bde7'
     or md5((select prosrc from pg_proc where oid = 'public.agent_area_report_make(uuid)'::regprocedure)) <> '89939b8fa3baf3a7e58b67a121c6a603' then
    raise exception 'The area report functions have changed since 125. Undo the later change first'; end if;
end $x$;

create or replace function public.area_report_lines(r public.area_reports) returns table (id uuid, address text, suburb text, sold_on date, price integer, bedrooms integer,
  floor_m2 numeric, land_m2 numeric, days integer, kind text, photos jsonb, earlier boolean, picked boolean, ticked boolean)
language plpgsql stable security definer set search_path = public as $$
declare f numeric := public.ql_num(r.subject->'floor_m2'); lo numeric; hi numeric;
begin
  if r.choose_by = 'price' then lo := r.price_low; hi := r.price_high; else lo := f * (100 - r.floor_tol) / 100; hi := f * (100 + r.floor_tol) / 100; end if;
  return query select s.*, y.picked, y.picked and not s.id = any (r.left_out)
    from public.area_report_sales(r.suburbs) s
    cross join lateral (select coalesce(case when r.choose_by = 'price' then s.price >= lo and s.price <= hi else s.floor_m2 >= lo and s.floor_m2 <= hi end, false) picked) y
    order by s.sold_on desc, s.address collate "C", s.price, s.id;
end $$;

create or replace function public.agent_area_report_make(p_id uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.area_reports; o public.area_reports; b jsonb; v int; sl text; k text; key text; had jsonb;
begin
  o := public.area_report_hold(p_id); r := public.area_report_settled(o);
  b := public.area_report_build(r);
  if to_jsonb(r) is distinct from to_jsonb(o) then
    update public.area_reports set own_listing = r.own_listing, choose_by = r.choose_by, price_low = r.price_low, price_high = r.price_high where id = r.id;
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
