-- Rollback test for migration 125 (an area report counts every suburb it names). tests/area-joined-rollback.js puts the whole migration inside the block, so one statement applies it,
-- runs the checks and then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented people, places and sales only (names Rb...); no email.
do $t$
declare bad text := ''; n_ok int := 0; u uuid := '00000000-0000-4000-8000-0000000001f5'; agent text; stranger text; td date := (now() at time zone 'Pacific/Auckland')::date; gid uuid; c1 uuid; c2 uuid; c3 uuid;
  r1 uuid; r2 uuid; r3 uuid; r4 uuid; j jsonb; b jsonb; x text; code text; fn0 text; acl0 text; reps0 text; cops0 text; seal1 text; ch timestamptz; many text[];
begin
  insert into auth.users (id, email) values (u, 'rb-u125@example.com'); insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', u, 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text; stranger := '{"email":"rb-stranger@example.com","sub":"33333333-3333-4333-8333-333333333333","role":"authenticated","aal":"aal2"}';
  perform set_config('request.jwt.claims', agent, true);
  insert into public.market_sales (address, suburb, sold_on, price, bedrooms, floor_m2, land_m2, days_to_sell, property_type, source, source_ref, photos) values
    ('1 Rbpine Road', 'Rbpine', td - 20, 640000, 3, 120, 600, 10, 'Residence', 'reinz', 'rb-125-1', '[]'), ('2 Rbpine Road', 'Rbpine', td - 30, 655000, 3, 131, 640, 30, 'Residence', 'reinz', 'rb-125-2', '[]'),
    ('3 Rbliber Road', 'Rbliber', td - 40, 600000, 3, 110, 640, 20, 'Residence', 'reinz', 'rb-125-3', '[]'), ('4 Rbliber Road', 'Rbliber', td - 41, 990000, 5, 240, 900, 20, 'Residence', 'reinz', 'rb-125-4', '[]'),
    ('5 Rbdalm Road', 'Rbdalm', td - 42, 610000, 3, 112, 640, 20, 'Residence', 'reinz', 'rb-125-5', '[]'), ('6 Rbother Road', 'Rbother', td - 43, 620000, 3, 112, 640, 20, 'Residence', 'reinz', 'rb-125-6', '[]');
  insert into public.crm_contacts (kind, display_name, first_name, status) values ('person', 'Robin Rbone', 'Robin', 'active') returning id into c1; insert into public.crm_contacts (kind, display_name, first_name, status) values ('person', 'Sam Rbtwo', 'Sam', 'active') returning id into c2;
  insert into public.crm_contacts (kind, display_name, first_name, status) values ('person', 'Pat Rbthree', 'Pat', 'active') returning id into c3;

  -- a report sent, and one half made, before the suburbs are joined
  execute 'set local role authenticated';
  r1 := (public.agent_area_report_new(jsonb_build_object('from', 'person', 'id', c1, 'kind', 'buyer'))->>'id')::uuid; perform public.agent_area_report_save(r1, '{"suburbs":["Rbpine"],"price_low":"500000","price_high":"700000"}');
  j := public.agent_area_report_make(r1); code := right(j->>'link', 14); perform public.agent_area_report_sent(r1, 'link');
  r2 := (public.agent_area_report_new(jsonb_build_object('from', 'person', 'id', c2, 'kind', 'buyer'))->>'id')::uuid; perform public.agent_area_report_save(r2, '{"suburbs":["Rbother","Rbliber"],"price_low":"500000","price_high":"700000"}');
  execute 'reset role';
  if coalesce(( j->'suburbs' = '["Rbpine"]' and (j->>'total')::int = 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('before the join: one suburb, its two sales'); end if;
  insert into public.suburb_groups (name, suburbs, mode) values ('RB Pine suburbs', array['Rbpine', 'Rbliber', 'Rbdalm'], 'one_suburb') returning id into gid;
  execute 'set local role authenticated'; b := public.agent_area_report_preview(r1); execute 'reset role';
  if coalesce(( b->'content'->'areas'->0->>'words' = 'Rbdalm, Rbliber and Rbpine' and (b->'content'->'areas'->0->>'sold')::int = 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the fault, as it is now: it names all three and counts one'); end if;
  select string_agg(p.oid::regprocedure::text || md5(p.prosrc), ',' order by p.oid) into fn0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname not in ('area_report_lines', 'agent_area_report_make');
  select string_agg(p.proname || p.proacl::text || p.prosecdef::text || p.provolatile::text || array_to_string(p.proconfig, ','), '|' order by p.proname) into acl0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('area_report_lines', 'agent_area_report_make');
  select md5(string_agg(to_jsonb(z)::text, '|' order by z.id)) into reps0 from public.area_reports z; select md5(string_agg(to_jsonb(z)::text, '|' order by z.id)) into cops0 from public.area_report_copies z;
  select changed_at into ch from public.area_reports where id = r1; select sha256 into seal1 from public.area_report_copies where report_id = r1;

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

  -- putting it on changes nothing that is kept, and nobody new may call anything
  if coalesce(( fn0 = (select string_agg(p.oid::regprocedure::text || md5(p.prosrc), ',' order by p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname not in ('area_report_lines', 'agent_area_report_make'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no other function changed'); end if;
  if coalesce(( acl0 = (select string_agg(p.proname || p.proacl::text || p.prosecdef::text || p.provolatile::text || array_to_string(p.proconfig, ','), '|' order by p.proname) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('area_report_lines', 'agent_area_report_make'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the two keep who may call them, and how they run'); end if;
  if coalesce(( reps0 = (select md5(string_agg(to_jsonb(z)::text, '|' order by z.id)) from public.area_reports z)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no report changed'); end if; if coalesce(( cops0 = (select md5(string_agg(to_jsonb(z)::text, '|' order by z.id)) from public.area_report_copies z)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and no copy'); end if;

  -- the report sent before the join
  execute 'set local role authenticated'; j := public.agent_area_report_get(r1); b := public.agent_area_report_preview(r1);
  if coalesce(( (j->>'total')::int = 5 and jsonb_array_length(j->'lines') = 4 and j->'units'->0->'suburbs' = '["Rbdalm", "Rbliber", "Rbpine"]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his screen counts all three'); end if;
  if coalesce(( (j->>'since')::int = 0 and not (j->>'changed')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and none of them is called new, or his change'); end if;
  if coalesce(( b->'content'->'areas'->0->>'words' = 'Rbdalm, Rbliber and Rbpine' and (b->'content'->'areas'->0->>'sold')::int = 5 and jsonb_array_length(b->'content'->'areas') = 1 and jsonb_array_length(b->'content'->'rows') = 5), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the preview: all three named, all three counted'); end if;
  execute 'reset role'; if coalesce(( reps0 = (select md5(string_agg(to_jsonb(z)::text, '|' order by z.id)) from public.area_reports z)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('looking writes nothing'); end if;
  x := (select md5(c.content::text) from public.area_report_copies c where c.report_id = r1);
  execute 'set local role authenticated'; j := public.agent_area_report_make(r1); execute 'reset role';
  if coalesce(( (j->>'version')::int = 2 and (select (c.content->'areas'->0->>'sold')::int = 5 and cardinality(c.sale_ids) = 5 and c.sha256 = encode(extensions.digest(c.content::text, 'sha256'), 'hex') from public.area_report_copies c where c.report_id = r1 and c.version = 2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('Update it: a second copy with all five sales'); end if;
  if coalesce(( (select c.content = b->'content' from public.area_report_copies c where c.report_id = r1 and c.version = 2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what they saw is what the preview showed'); end if;
  if coalesce(( (select md5(c.content::text) = x and c.sha256 = seal1 and (c.content->'areas'->0->>'sold')::int = 2 from public.area_report_copies c where c.report_id = r1 and c.version = 1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the first copy stays as it was sent'); end if;
  if coalesce(( right(j->>'link', 14) = code and j->>'status' = 'sent' and j->'sent_at' <> 'null'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same link, still marked sent'); end if;
  if coalesce(( (select z.suburbs = array['Rbpine', 'Rbdalm', 'Rbliber'] and z.changed_at = ch from public.area_reports z where z.id = r1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the three are kept with it, his own first'); end if;
  insert into public.market_sales (address, suburb, sold_on, price, bedrooms, floor_m2, land_m2, days_to_sell, property_type, source, source_ref, photos) values ('7 Rbdalm Road', 'Rbdalm', td - 1, 630000, 3, 112, 640, 20, 'Residence', 'reinz', 'rb-125-7', '[]');
  execute 'set local role authenticated'; if coalesce(( (public.agent_area_report_get(r1)->>'since')::int = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a sale since, in any of the three, is one since: on its page'); end if; if coalesce(( (public.agent_area_reports(c1)->0->>'since')::int = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and on the list'); end if;

  -- the half made one: two areas, the joined one second
  j := public.agent_area_report_make(r2); execute 'reset role';
  if coalesce(( (select z.suburbs = array['Rbother', 'Rbliber', 'Rbdalm', 'Rbpine'] from public.area_reports z where z.id = r2)
    and (select c.content->'areas'->0->>'name' = 'Rbother' and (c.content->'areas'->0->>'sold')::int = 1 and c.content->'areas'->1->>'name' = 'RB Pine suburbs' and (c.content->'areas'->1->>'sold')::int = 6 from public.area_report_copies c where c.report_id = r2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a draft from before the join: his first suburb still first, both areas whole'); end if;

  -- nothing joined: as before. Sixteen kept, one of them joined since: counted in full, and never held up by the limit on what is kept
  execute 'set local role authenticated'; r3 := (public.agent_area_report_new(jsonb_build_object('from', 'person', 'id', c3, 'kind', 'buyer'))->>'id')::uuid; perform public.agent_area_report_save(r3, '{"suburbs":["Rbother"],"price_low":"500000","price_high":"700000"}');
  j := public.agent_area_report_make(r3); execute 'reset role'; if coalesce(( j->'suburbs' = '["Rbother"]' and (j->>'total')::int = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a suburb on its own is as it was'); end if;
  many := array(select 'Rbmany ' || chr(64 + i) from generate_series(1, 15) i) || 'Rbpine'::text; update public.area_reports set suburbs = many where id = r3;
  execute 'set local role authenticated'; j := public.agent_area_report_make(r3); execute 'reset role'; if coalesce(( (j->>'version')::int = 2 and (j->>'total')::int = 6 and (select z.suburbs = many from public.area_reports z where z.id = r3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sixteen, and more once joined'); end if;

  -- the join taken off again: the ones kept with it stay, each as itself
  update public.suburb_groups set mode = 'never_mix' where id = gid;
  execute 'set local role authenticated'; b := public.agent_area_report_preview(r1); execute 'reset role'; if coalesce(( jsonb_array_length(b->'content'->'areas') = 3 and b->'content'->'areas'->0->>'name' = 'Rbpine'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no longer joined: three areas, each its own'); end if;
  perform set_config('request.jwt.claims', stranger, true); execute 'set local role authenticated'; begin execute  format('select public.agent_area_report_make(%L)', r1); bad := bad || E'\n' || upper('someone else signed in') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone else signed in') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; execute 'reset role';

  if bad <> '' then raise exception 'ROLLBACK, SOMETHING IS WRONG (% right): %', n_ok, bad; end if;
  raise exception 'ROLLBACK % checks as expected, nothing kept.', n_ok;
end $t$;
