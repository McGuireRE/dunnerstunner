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
  CHECK('before the join: one suburb, its two sales', j->'suburbs' = '["Rbpine"]' and (j->>'total')::int = 2);
  insert into public.suburb_groups (name, suburbs, mode) values ('RB Pine suburbs', array['Rbpine', 'Rbliber', 'Rbdalm'], 'one_suburb') returning id into gid;
  execute 'set local role authenticated'; b := public.agent_area_report_preview(r1); execute 'reset role';
  CHECK('the fault, as it is now: it names all three and counts one', b->'content'->'areas'->0->>'words' = 'Rbdalm, Rbliber and Rbpine' and (b->'content'->'areas'->0->>'sold')::int = 2);
  select string_agg(p.oid::regprocedure::text || md5(p.prosrc), ',' order by p.oid) into fn0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname not in ('area_report_lines', 'agent_area_report_make');
  select string_agg(p.proname || p.proacl::text || p.prosecdef::text || p.provolatile::text || array_to_string(p.proconfig, ','), '|' order by p.proname) into acl0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('area_report_lines', 'agent_area_report_make');
  select md5(string_agg(to_jsonb(z)::text, '|' order by z.id)) into reps0 from public.area_reports z; select md5(string_agg(to_jsonb(z)::text, '|' order by z.id)) into cops0 from public.area_report_copies z;
  select changed_at into ch from public.area_reports where id = r1; select sha256 into seal1 from public.area_report_copies where report_id = r1;

  __MIGRATION__

  -- putting it on changes nothing that is kept, and nobody new may call anything
  CHECK('no other function changed', fn0 = (select string_agg(p.oid::regprocedure::text || md5(p.prosrc), ',' order by p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname not in ('area_report_lines', 'agent_area_report_make')));
  CHECK('the two keep who may call them, and how they run', acl0 = (select string_agg(p.proname || p.proacl::text || p.prosecdef::text || p.provolatile::text || array_to_string(p.proconfig, ','), '|' order by p.proname) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('area_report_lines', 'agent_area_report_make')));
  CHECK('no report changed', reps0 = (select md5(string_agg(to_jsonb(z)::text, '|' order by z.id)) from public.area_reports z)); CHECK('and no copy', cops0 = (select md5(string_agg(to_jsonb(z)::text, '|' order by z.id)) from public.area_report_copies z));

  -- the report sent before the join
  execute 'set local role authenticated'; j := public.agent_area_report_get(r1); b := public.agent_area_report_preview(r1);
  CHECK('his screen counts all three', (j->>'total')::int = 5 and jsonb_array_length(j->'lines') = 4 and j->'units'->0->'suburbs' = '["Rbdalm", "Rbliber", "Rbpine"]');
  CHECK('and none of them is called new, or his change', (j->>'since')::int = 0 and not (j->>'changed')::boolean);
  CHECK('the preview: all three named, all three counted', b->'content'->'areas'->0->>'words' = 'Rbdalm, Rbliber and Rbpine' and (b->'content'->'areas'->0->>'sold')::int = 5 and jsonb_array_length(b->'content'->'areas') = 1 and jsonb_array_length(b->'content'->'rows') = 5);
  execute 'reset role'; CHECK('looking writes nothing', reps0 = (select md5(string_agg(to_jsonb(z)::text, '|' order by z.id)) from public.area_reports z));
  x := (select md5(c.content::text) from public.area_report_copies c where c.report_id = r1);
  execute 'set local role authenticated'; j := public.agent_area_report_make(r1); execute 'reset role';
  CHECK('Update it: a second copy with all five sales', (j->>'version')::int = 2 and (select (c.content->'areas'->0->>'sold')::int = 5 and cardinality(c.sale_ids) = 5 and c.sha256 = encode(extensions.digest(c.content::text, 'sha256'), 'hex') from public.area_report_copies c where c.report_id = r1 and c.version = 2));
  CHECK('what they saw is what the preview showed', (select c.content = b->'content' from public.area_report_copies c where c.report_id = r1 and c.version = 2));
  CHECK('the first copy stays as it was sent', (select md5(c.content::text) = x and c.sha256 = seal1 and (c.content->'areas'->0->>'sold')::int = 2 from public.area_report_copies c where c.report_id = r1 and c.version = 1));
  CHECK('the same link, still marked sent', right(j->>'link', 14) = code and j->>'status' = 'sent' and j->'sent_at' <> 'null'::jsonb);
  CHECK('the three are kept with it, his own first', (select z.suburbs = array['Rbpine', 'Rbdalm', 'Rbliber'] and z.changed_at = ch from public.area_reports z where z.id = r1));
  insert into public.market_sales (address, suburb, sold_on, price, bedrooms, floor_m2, land_m2, days_to_sell, property_type, source, source_ref, photos) values ('7 Rbdalm Road', 'Rbdalm', td - 1, 630000, 3, 112, 640, 20, 'Residence', 'reinz', 'rb-125-7', '[]');
  execute 'set local role authenticated'; CHECK('a sale since, in any of the three, is one since: on its page', (public.agent_area_report_get(r1)->>'since')::int = 1); CHECK('and on the list', (public.agent_area_reports(c1)->0->>'since')::int = 1);

  -- the half made one: two areas, the joined one second
  j := public.agent_area_report_make(r2); execute 'reset role';
  CHECK('a draft from before the join: his first suburb still first, both areas whole', (select z.suburbs = array['Rbother', 'Rbliber', 'Rbdalm', 'Rbpine'] from public.area_reports z where z.id = r2)
    and (select c.content->'areas'->0->>'name' = 'Rbother' and (c.content->'areas'->0->>'sold')::int = 1 and c.content->'areas'->1->>'name' = 'RB Pine suburbs' and (c.content->'areas'->1->>'sold')::int = 6 from public.area_report_copies c where c.report_id = r2));

  -- nothing joined: as before. Sixteen kept, one of them joined since: counted in full, and never held up by the limit on what is kept
  execute 'set local role authenticated'; r3 := (public.agent_area_report_new(jsonb_build_object('from', 'person', 'id', c3, 'kind', 'buyer'))->>'id')::uuid; perform public.agent_area_report_save(r3, '{"suburbs":["Rbother"],"price_low":"500000","price_high":"700000"}');
  j := public.agent_area_report_make(r3); execute 'reset role'; CHECK('a suburb on its own is as it was', j->'suburbs' = '["Rbother"]' and (j->>'total')::int = 1);
  many := array(select 'Rbmany ' || chr(64 + i) from generate_series(1, 15) i) || 'Rbpine'::text; update public.area_reports set suburbs = many where id = r3;
  execute 'set local role authenticated'; j := public.agent_area_report_make(r3); execute 'reset role'; CHECK('sixteen, and more once joined', (j->>'version')::int = 2 and (j->>'total')::int = 6 and (select z.suburbs = many from public.area_reports z where z.id = r3));

  -- the join taken off again: the ones kept with it stay, each as itself
  update public.suburb_groups set mode = 'never_mix' where id = gid;
  execute 'set local role authenticated'; b := public.agent_area_report_preview(r1); execute 'reset role'; CHECK('no longer joined: three areas, each its own', jsonb_array_length(b->'content'->'areas') = 3 and b->'content'->'areas'->0->>'name' = 'Rbpine');
  perform set_config('request.jwt.claims', stranger, true); execute 'set local role authenticated'; REFUSED('someone else signed in', format('select public.agent_area_report_make(%L)', r1), 'Agent only'); execute 'reset role';

  if bad <> '' then raise exception 'ROLLBACK, SOMETHING IS WRONG (% right): %', n_ok, bad; end if;
  raise exception 'ROLLBACK % checks as expected, nothing kept.', n_ok;
end $t$;
