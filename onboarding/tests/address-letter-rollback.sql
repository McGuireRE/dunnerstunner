-- Rollback test for migration 055 (a house number's letter with or without a space). Run with onboarding/tests/address-letter-rollback.js,
-- which puts the read-only check (tests/address-letter-check.sql) and the whole migration inside the block; it raises at the end, so
-- nothing is kept. Lower case reads as expected; CAPITALS mean something was wrong. Needs the stand-in chain to 054 (the chain to 053 as
-- tests/sales-library-rollback.sql says, then 054; local PostgreSQL only, never live). Invented data only (every address marked Rb).
do $t$
declare out text := ''; x text; j jsonb; n int; pid uuid; a uuid; b uuid; c uuid; d uuid; e uuid; k uuid; td date := (now() at time zone 'Pacific/Auckland')::date;
  others_before text; grants_before text; trg_before text; pol_before text; untouched_before text; snaps_before text; check_out text;
  agent text := '{"sub":"00000000-0000-4000-8000-0000000000e4","email":"rb-agent@example.com","role":"authenticated"}';
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent') on conflict do nothing;
  perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address) values ('19B Rbesplanade, Rbwarrington') returning id into pid;
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, property_type, source, listing_id, gathered_at) values
    ('Rbwarrington', td - 10, 700000, '19 B Rbesplanade', 3, 'house', 'reinz', 'RB-A', now() - interval '9 days'),
    ('Rbwarrington', td - 200, 600000, '19B Rbesplanade', 3, 'house', 'reinz', 'RB-B', now() - interval '9 days'),
    ('Rbwarrington', td - 20, 500000, '344 C Rbhighgate', 2, 'house', 'reinz', 'RB-C', now() - interval '9 days'),
    ('Rbwarrington', td - 30, 450000, '229D Rbhighgate', 2, 'house', 'reinz', 'RB-D', now() - interval '9 days'),
    ('Rbwarrington', td - 30, 451000, '229 D Rbhighgate', 2, 'house', 'reinz', 'RB-E', now() - interval '9 days'),
    ('Rbwarrington', td - 40, 300000, 'Lot 2 Rbex Road', null, 'section', 'reinz', 'RB-F', now() - interval '9 days'),
    ('Rbwarrington', td - 40, 310000, 'Lot 3 Rbex Road', null, 'section', 'reinz', 'RB-G', now() - interval '9 days'),
    ('Rbwarrington', td - 50, 520000, '14A Rbex Street', 3, 'house', 'reinz', 'RB-H', now() - interval '9 days'),
    ('Rbwarrington', td - 50, 530000, '14 Rbex Street', 3, 'house', 'reinz', 'RB-I', now() - interval '9 days'),
    ('Rbwarrington', td - 60, 400000, 'Flat 2/14 B Rbhighgate', 2, 'unit', 'reinz', 'RB-J', now() - interval '9 days'),
    ('Rbwarrington', td - 61, 410000, '3 A Rbduke Street', 3, 'house', 'reinz', 'RB-K', now() - interval '9 days'),
    ('Rbwarrington', td - 62, 420000, '7 E Rbhighgate', 3, 'house', 'reinz', 'RB-L', now() - interval '9 days');
  select id into a from public.market_sales where listing_id = 'RB-A'; select id into b from public.market_sales where listing_id = 'RB-B';
  select id into d from public.market_sales where listing_id = 'RB-D'; select id into e from public.market_sales where listing_id = 'RB-E';
  select id into k from public.market_sales where listing_id = 'RB-K';
  perform public.agent_property_note_add(a, 'RB note on 19 B.', 'prospects');
  perform public.agent_sale_correct(a, 'bedrooms', '4');                       -- from 19 B's sale on (td - 10)
  perform public.agent_sale_correct(e, 'land_m2', '640', 'RB older');          -- the same field and date on both spellings of 229 D
  perform public.agent_sale_correct(d, 'land_m2', '650', 'RB newer');
  update public.sale_corrections set set_at = now() - interval '1 hour' where note = 'RB older';
  delete from public.market_sales where listing_id = 'RB-L';                    -- Tim removed "7 E Rbhighgate"
  update public.market_sales set updated_at = now() - interval '9 days';       -- as stored days ago
  if public.sales_addr_key('19 B Rbesplanade', 'Rbwarrington') = public.sales_addr_key('19B Rbesplanade', 'Rbwarrington') then out := out || 'BEFORE 055 THE SPELLINGS ALREADY MATCH; ';
  else out := out || 'before: 19 B and 19B keyed apart (the live problem); '; end if;
  -- the read-only check, as it would be run on live before 055
  select string_agg(q.what || ':' || coalesce(q.address, '') || coalesce('>' || q.other, ''), ' | ' order by q.what, q.address) into check_out from (__CHECK__) q;

  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'sales_addr_fold';
  select string_agg(p.proname || '=' || coalesce(p.proacl::text, '') || '/' || p.prosecdef::text, ' ' order by p.proname) into grants_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'sales_%';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select string_agg(polname || md5(coalesce(pg_get_expr(polqual, polrelid), '') || coalesce(pg_get_expr(polwithcheck, polrelid), '')), ',' order by polname) into pol_before from pg_policy;
  select string_agg(to_jsonb(s)::text, '|' order by id) into untouched_before from public.market_sales s where s.listing_id in ('RB-B', 'RB-D', 'RB-F', 'RB-G', 'RB-H', 'RB-I', 'RB-K');
  select string_agg(to_jsonb(s)::text, '|' order by id) into snaps_before from public.appraisal_snapshots s;

  $mig$__MIGRATION__$mig$;

  -- ── what the check listed beforehand ──
  if check_out like '%key changes:19 B Rbesplanade%' and check_out like '%key changes:229 D Rbhighgate%' and check_out like '%key changes:344 C Rbhighgate%'
     and check_out like '%key changes:Flat 2/14 B Rbhighgate%' and check_out not like '%key changes:14A%' and check_out not like '%key changes:Lot%' and check_out not like '%key changes:3 A Rbduke%'
     and check_out like '%would share:229%Rbhighgate>%229%Rbhighgate%' and check_out like '%note moves:RB note on 19 B.%' and check_out like '%correction moves:bedrooms%'
     and check_out like '%correction moves:land_m2%' and check_out like '%removal rekeys:7 E Rbhighgate%' and check_out not like '%property file keys%' then
    out := out || 'the read-only check listed the key changes, the pair that would share a key and date, the notes, corrections and removal to move; ';
  else out := out || 'CHECK WRONG: ' || coalesce(check_out, 'nothing') || '; '; end if;
  -- ── the keys ──
  select string_agg(listing_id || '=' || addr_key, ' ' order by listing_id) into x from public.market_sales where listing_id like 'RB-%';
  if x = 'RB-A=19b rbesplanade|rbwarrington RB-B=19b rbesplanade|rbwarrington RB-C=344c rbhighgate|rbwarrington RB-D=229d rbhighgate|rbwarrington RB-E=229d rbhighgate|rbwarrington'
       || ' RB-F=lot2 rbex rd|rbwarrington RB-G=lot3 rbex rd|rbwarrington RB-H=14a rbex st|rbwarrington RB-I=14 rbex st|rbwarrington RB-J=2/14b rbhighgate|rbwarrington RB-K=3a rbduke st|rbwarrington' then
    out := out || 'stored keys worked out again: 19 B and 19B, 344 C, 229 D and 229D, 2/14 B together; Lot 2 and Lot 3, 14A and 14 still apart; 3 A Duke Street as before; ';
  else out := out || 'KEYS WRONG: ' || x || '; '; end if;
  select string_agg(coalesce(public.sales_addr_key(t, 'Rbwarrington'), 'null'), ' ; ' order by o) into x from (values (1, '19 B Rbesplanade, Rbwarrington'), (2, 'Unit 2/14 B Rbhighgate'),
    (3, '2/14 Rbhighgate'), (4, 'Flat B, 14 Rbhighgate'), (5, '14 Rbhighgate'), (6, '123 Rbridge Road RD 2'), (7, 'Lot 2 Rbex Road'), (8, '14 A Rbex Street'), (9, '5 Rbhighgate Rbwarrington')) v(o, t);
  if x = '19b rbesplanade|rbwarrington ; 2/14b rbhighgate|rbwarrington ; 2/14 rbhighgate|rbwarrington ; b/14 rbhighgate|rbwarrington ; 14 rbhighgate|rbwarrington ; 123 rbridge rd|rbwarrington ; lot2 rbex rd|rbwarrington ; 14a rbex st|rbwarrington ; 5 rbhighgate|rbwarrington' then
    out := out || 'unit slashes, Flat B, plain numbers, RD and a suburb without a comma as before; '; else out := out || 'OTHER KEYS CHANGED: ' || x || '; '; end if;
  if public.sales_prop_key('19 B Rbesplanade, Rbwarrington') = '19b rbesplanade|rbwarrington' and (select property_id from public.sales_library_read('tim', array[a])) = pid then
    out := out || 'the property file 19B Rbesplanade now links to the sale written 19 B; '; else out := out || 'PROPERTY LINK WRONG; '; end if;
  -- ── nothing merged; untouched rows untouched ──
  if (select count(*) from public.market_sales where listing_id in ('RB-D', 'RB-E')) = 2 then out := out || 'the two 229 D sales on the same day are both kept, for Tim to look at; '; else out := out || 'SALES MERGED; '; end if;
  select string_agg(to_jsonb(s)::text, '|' order by id) into x from public.market_sales s where s.listing_id in ('RB-B', 'RB-D', 'RB-F', 'RB-G', 'RB-H', 'RB-I', 'RB-K');
  if x = untouched_before then out := out || 'sales whose key didn''t change are untouched (updated_at too); '; else out := out || 'AN UNCHANGED SALE WAS TOUCHED; '; end if;
  if (select updated_at > now() - interval '1 minute' from public.market_sales where id = a) then out := out || 'a sale whose key changed shows it changed; '; else out := out || 'CHANGED SALE NOT MARKED; '; end if;
  -- ── notes, corrections and removals move with the key ──
  j := public.agent_sale_get(b);
  if jsonb_array_length(j->'notes') = 1 and (j->>'bedrooms')::int = 3 and (public.agent_sale_get(a)->>'bedrooms')::int = 4 then
    out := out || 'the note on 19 B shows on 19B''s sale too; the bedrooms correction applies from 19 B''s sale on, not to the earlier 19B sale; ';
  else out := out || 'NOTES OR CORRECTIONS NOT MOVED: ' || j::text || '; '; end if;
  if (select count(*) from public.sale_corrections where field = 'land_m2' and cleared_at is null) = 1 and (select note from public.sale_corrections where field = 'land_m2' and cleared_at is null) = 'RB newer'
     and (select cleared_by from public.sale_corrections where note = 'RB older') = '055 joined two spellings' and (public.agent_sale_get(e)->>'land_m2')::numeric = 650 then
    out := out || 'two corrections of the same thing under the two spellings: the newer stays, the older is kept as cleared; ';
  else out := out || 'CLASH WRONG; '; end if;
  if not exists (select 1 from public.sale_corrections where prop_key in ('19 b rbesplanade|rbwarrington', '229 d rbhighgate|rbwarrington'))
     and not exists (select 1 from public.property_notes where prop_key = '19 b rbesplanade|rbwarrington') then out := out || 'nothing left on an old key; '; else out := out || 'ORPHANS ON AN OLD KEY; '; end if;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('address', '7E Rbhighgate', 'suburb', 'Rbwarrington', 'sold_on', td - 62, 'price', 420000))));
  if (j->>'added')::int = 0 and j->'skipped'->0->>'why' like 'You removed this sale%' then out := out || 'a removed sale stays removed under the other spelling; '; else out := out || 'REMOVED SALE CAME BACK: ' || j::text || '; '; end if;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('address', '19 B Rbesplanade', 'suburb', 'Rbwarrington', 'sold_on', td - 10, 'price', 700000))));
  if (j->>'added')::int = 0 and (j->'ids'->>0)::uuid = a then out := out || 'an import spelling it the other way matches the stored sale; '; else out := out || 'IMPORT MADE A DUPLICATE: ' || j::text || '; '; end if;
  -- ── nothing else changed ──
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'sales_addr_fold';
  if x = others_before then out := out || 'every other function unchanged; '; else out := out || 'ANOTHER FUNCTION CHANGED; '; end if;
  select string_agg(p.proname || '=' || coalesce(p.proacl::text, '') || '/' || p.prosecdef::text, ' ' order by p.proname) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'sales_%';
  if x = grants_before then out := out || 'grants unchanged (Tim still calls the fold); '; else out := out || 'GRANTS CHANGED; '; end if;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal;
  if x = trg_before then out := out || 'triggers unchanged; '; else out := out || 'A TRIGGER CHANGED; '; end if;
  select string_agg(polname || md5(coalesce(pg_get_expr(polqual, polrelid), '') || coalesce(pg_get_expr(polwithcheck, polrelid), '')), ',' order by polname) into x from pg_policy;
  if x = pol_before then out := out || 'policies unchanged; '; else out := out || 'A POLICY CHANGED; '; end if;
  select string_agg(to_jsonb(s)::text, '|' order by id) into x from public.appraisal_snapshots s;
  if x is not distinct from snaps_before then out := out || 'sealed copies unchanged; '; else out := out || 'A SEALED COPY CHANGED; '; end if;
  if to_regclass('pg_temp.rekey_055') is null then out := out || 'the working table is gone; '; else out := out || 'WORKING TABLE LEFT; '; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
