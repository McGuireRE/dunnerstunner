-- Migration 115 (Professionals) tried on made-up people, firms and agencies (tests/professionals-rollback.js says how). It raises at the end, so nothing is
-- kept. The answer it raises starts with ROLLBACK and lists any check that failed first. Every name here is invented (Rbpro..), emails at example.com.
do $t$
declare sr text; bad text[]; n int; ag text; uid uuid; td date := (now() at time zone 'Pacific/Auckland')::date; r jsonb; r2 jsonb; b jsonb; x text; i int; v uuid; c0 int; c1 int; fns text; fns2 text;
  l1 uuid; l2 uuid; l3 uuid; l4 uuid; a1 uuid; a2 uuid; p1 uuid; p2 uuid; p3 uuid; t1 uuid; t2 uuid; t3 uuid; f1 uuid; f2 uuid; of1 uuid; of2 uuid; seen text; pr uuid;
part int := coalesce(nullif(split_part(current_setting('rb.part', true), '/', 1), '')::int, 0);
begin
  -- in six pieces for live, where all of it is too slow for one go: `set local rb.part = '1/6'` first. Unset: all of it
  if part not between 0 and 6 then raise exception 'rb.part is not a piece of six'; end if;
  perform set_config('lock_timeout', '3s', true);
  select md5(string_agg(md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into fns from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('person_join_carry', 'double_known', 'double_plan', 'search_rows', 'agent_search');
  sr := pg_get_functiondef('public.search_rows()'::regprocedure) || pg_get_functiondef('public.agent_search(text,jsonb)'::regprocedure);
  execute $mig$__MIGRATION__$mig$;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into fns2 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('person_join_carry', 'double_known', 'double_plan', 'search_rows', 'agent_search') and p.proname !~ '^(agent_)?(professional|trade_rename|details_|area_idea)';
  select email into ag from public.agents order by created_at limit 1;
  select coalesce((select u.id from auth.users u where lower(u.email) = lower(ag) limit 1), gen_random_uuid()) into uid;
  create temp table prres (k text, ok boolean) on commit drop;
  create function pg_temp.ck(k text, ok boolean) returns void language sql as $q$ insert into prres values ($1, coalesce($2, false)) $q$;
  create function pg_temp.no(q text) returns text language plpgsql as $q$ begin execute q; return ''; exception when others then return sqlerrm; end $q$;
  create function pg_temp.tim(em text, uid uuid) returns void language sql as $q$ select set_config('request.jwt.claims', jsonb_build_object('email', em, 'role', 'authenticated', 'aal', 'aal2', 'sub', uid)::text, true) $q$;
  create function pg_temp.row(k text) returns jsonb language sql as $q$ select e from jsonb_array_elements(public.agent_professionals()->'rows') e where e->>'key' = $1 $q$;

  -- 1. who may do what
  perform pg_temp.ck('no other function changed', fns = fns2);
  perform pg_temp.tim('rb-stranger@example.com', gen_random_uuid());
  foreach x in array array['public.agent_professionals()', 'public.agent_professional(gen_random_uuid())', 'public.agent_professional_make(''trade'', null, ''{}'')', 'public.agent_professional_save(gen_random_uuid(), ''{}'')', 'public.agent_professional_order(array[gen_random_uuid()])',
      'public.agent_trade_rename(''a'', ''b'')', 'public.agent_details_file(''{}'')', 'public.agent_details_set(gen_random_uuid(), ''{}'')', 'public.agent_area_ideas_file(''{}'')', 'public.agent_area_idea(gen_random_uuid(), true)', 'public.agent_professional_site(''a.example.com'', true, current_date, '''')'] loop
    perform pg_temp.ck('a stranger: ' || x, pg_temp.no('select ' || x) = 'Agent only'); end loop;
  perform pg_temp.ck('nobody else may call', not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^(agent_)?(professional|trade_rename|details_|area_idea)'
     and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('service_role', p.oid, 'execute') and p.proname not like 'agent\_%' or has_function_privilege('authenticated', p.oid, 'execute') <> (p.proname like 'agent\_%'))));
  perform pg_temp.ck('every one is a definer with its path set, where it writes', not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^agent_(professional|trade_rename|details_|area_idea)' and (not p.prosecdef or p.proconfig::text !~ 'search_path')));
  perform pg_temp.ck('tables: read only, by the agent', not exists (select 1 from unnest(array['professionals', 'licensee_details', 'lawyer_area_ideas', 'professional_sites']) t(t), unnest(array['anon', 'authenticated', 'service_role']) w(w), unnest(array['select', 'insert', 'update', 'delete', 'truncate']) v(v)
     where has_table_privilege(w.w, 'public.' || t.t, v.v) <> (w.w = 'authenticated' and v.v = 'select')) and (select bool_and(c.relrowsecurity) from pg_class c where c.oid in ('public.professionals'::regclass, 'public.licensee_details'::regclass, 'public.lawyer_area_ideas'::regclass, 'public.professional_sites'::regclass)));

  -- 2. the registers, made up
  perform pg_temp.tim(ag, uid);
  c0 := jsonb_array_length(public.agent_professionals()->'rows');
  r := public.agent_directory_refresh(jsonb_build_object('format', 'mre.directory/1', 'list', 'lawyers', 'source', 'nzls', 'full', false, 'gathered_on', td, 'rows', jsonb_build_array(
    jsonb_build_object('name', 'Rbpro Alma Quill', 'firm', 'Rbpro Quill Law', 'areas', jsonb_build_array('Property', 'Family'), 'email', 'alma.rbpro@example.com', 'phone', '03 999 9001', 'firm_phone', '03 999 9000'),
    jsonb_build_object('name', 'Rbpro Bede Ink', 'firm', 'Rbpro Quill Law', 'email', 'bede.rbpro@example.com', 'phone', '021 999 9002', 'firm_phone', '03 999 9000'),
    jsonb_build_object('name', 'Rbpro Cass Vellum', 'firm', 'Rbpro Vellum and Co', 'areas', jsonb_build_array('Intellectual property'), 'phone', '', 'firm_phone', '03 999 9100'),
    jsonb_build_object('name', 'Rbpro Dov Blott', 'firm', 'Rbpro Vellum and Co')))); 
  r := public.agent_directory_refresh(jsonb_build_object('format', 'mre.directory/1', 'list', 'agents', 'source', 'rea', 'full', false, 'gathered_on', td, 'rows', jsonb_build_array(
    jsonb_build_object('name', 'Rbpro Edie Sold', 'agency', 'Rbpro Realty', 'office', 'North', 'licence_number', '99900001'), jsonb_build_object('name', 'Rbpro Finn Open', 'agency', 'Rbpro Realty', 'office', 'South', 'licence_number', '99900002'))));
  select id into l1 from public.lawyers where name = 'Rbpro Alma Quill'; select id into l2 from public.lawyers where name = 'Rbpro Bede Ink'; select id into l3 from public.lawyers where name = 'Rbpro Cass Vellum'; select id into l4 from public.lawyers where name = 'Rbpro Dov Blott';
  select id, agency_id into a1, of1 from public.licensees where name = 'Rbpro Edie Sold'; select id, agency_id into a2, of2 from public.licensees where name = 'Rbpro Finn Open'; select firm_id into f1 from public.lawyers where id = l1; select firm_id into f2 from public.lawyers where id = l3;
  perform pg_temp.ck('the six show with no profile', jsonb_array_length(public.agent_professionals()->'rows') = c0 + 6 and pg_temp.row('l:' || l1)->'contact_id' = 'null'::jsonb);
  r := pg_temp.row('l:' || l1);
  perform pg_temp.ck('a lawyer''s row', r->>'name' = 'Rbpro Alma Quill' and r->>'business' = 'Rbpro Quill Law' and r->'areas' = '["Family", "Property"]' and (r->>'property')::boolean and r->>'phone' = '03 999 9001' and r->>'email' = 'alma.rbpro@example.com' and not (r->>'starred')::boolean and r->'moved' = 'null'::jsonb);
  perform pg_temp.ck('no own phone: the firm''s', pg_temp.row('l:' || l3)->>'phone' = '03 999 9100');
  perform pg_temp.ck('an agent''s row', (select e->>'agency' = 'Rbpro Realty' and e->>'office' = 'North' and e->>'phone' = '' and e->>'email' = '' and not (e->>'own')::boolean from (select pg_temp.row('a:' || a1) e) q));
  perform pg_temp.ck('reading made nobody', not exists (select 1 from public.professionals where lawyer_id in (l1, l2, l3) or licensee_id in (a1, a2)));

  -- 3. a star makes one person, once
  select count(*) into c0 from public.crm_contacts;
  r := public.agent_professional_make('lawyer', l1, '{"starred":true,"why":"Quick and kind"}'); p1 := (r->>'contact_id')::uuid;
  perform pg_temp.ck('starred', r->>'state' = 'made' and (r->'row'->>'starred')::boolean and r->'row'->>'why' = 'Quick and kind' and r->'row'->>'contact_id' = p1::text);
  r := public.agent_professional_make('lawyer', l1, '{"starred":true}');
  perform pg_temp.ck('a second tap finds the first', r->>'state' = 'there' and (r->>'contact_id')::uuid = p1 and (select count(*) from public.crm_contacts) = c0 + 1);
  perform pg_temp.ck('their email is on them as found, their landline isn''t', (select string_agg(m.kind || ':' || m.value || ':' || m.got || ':' || m.found_where, ',') from public.crm_contact_methods m where m.contact_id = p1) = 'email:alma.rbpro@example.com:found:Law Society register');
  perform pg_temp.ck('no emails agreed to, no goal, not connected', (select c.marketing_consent = 'unknown' and c.relationship = 'contact' and c.contact_since is null and c.kind = 'person' from public.crm_contacts c where c.id = p1));
  perform pg_temp.ck('on a file with that email they are the same person', (select f.contact_id = p1 and f.doubt is null from public.person_find('Rbpro Alma Quill', null, 'Alma.rbpro@example.com', null, true, 'x') f));
  r := public.agent_professional_make('lawyer', l2, '{"starred":true}'); p2 := (r->>'contact_id')::uuid;
  perform pg_temp.ck('a mobile is kept', (select count(*) from public.crm_contact_methods m where m.contact_id = p2 and m.kind = 'mobile') = 1);
  perform pg_temp.ck('two at one firm are not doubles', not exists (select 1 from public.doubles_pairs() d where d.kind = 'person' and (d.a in (p1, p2) or d.b in (p1, p2))));
  perform pg_temp.ck('a register entry nobody has', pg_temp.no(format('select public.agent_professional_make(''lawyer'', %L)', gen_random_uuid())) like 'That lawyer isn''t%' and pg_temp.no('select public.agent_professional_make(''lawyer'', null)') like 'That lawyer isn''t%' and pg_temp.no(format('select public.agent_professional_make(''trade'', %L)', l3)) like 'A trade isn''t%' and pg_temp.no('select public.agent_professional_make(''chef'', null)') like 'Say whether%');

  if part in (0, 1) then
  -- 4. an agent: a profile, never a star
  perform pg_temp.ck('an agent can''t be starred', pg_temp.no(format('select public.agent_professional_make(''agent'', %L, ''{"starred":true}'')', a1)) like 'An agent can''t%' and not exists (select 1 from public.professionals where licensee_id = a1));
  r := public.agent_professional_make('agent', a1); p3 := (r->>'contact_id')::uuid;
  perform pg_temp.ck('nor afterwards', r->>'state' = 'made' and pg_temp.no(format('select public.agent_professional_save(%L, ''{"starred":true}'')', p3)) like 'An agent can''t%' and pg_temp.no(format('update public.professionals set starred_at = now() where contact_id = %L', p3)) like '%professionals_no_agent_star%');

  -- 5. trades
  r := public.agent_professional_make('trade', null, '{"name":"Rbpro Gus Beam","business":"Rbpro Beam Builders","phone":"021 999 9003","email":"Gus.rbpro@example.com","website":"rbpro.example.com","trades":["Builders"," builders ","Roofers"],"key":"rbpro-key-1","starred":true}'); t1 := (r->>'contact_id')::uuid;
  perform pg_temp.ck('a trade', r->>'state' = 'made' and r->'row'->'trades' = '["Builders", "Roofers"]' and r->'row'->>'business' = 'Rbpro Beam Builders' and r->'row'->>'phone' = '021 999 9003' and r->'row'->>'email' = 'gus.rbpro@example.com' and r->'row'->>'key' = 'p:' || t1);
  r := public.agent_professional_make('trade', null, '{"name":"Rbpro Gus Beam","trades":["Builders"],"key":"rbpro-key-1"}');
  perform pg_temp.ck('the same Add twice', r->>'state' = 'there' and (r->>'contact_id')::uuid = t1);
  select count(*) into c0 from public.crm_contacts;
  r := public.agent_professional_make('trade', null, '{"name":"Gus Rbpro Beam","trades":["Painters"],"key":"rbpro-key-2"}');
  perform pg_temp.ck('somebody like them: asked, nothing made', r->>'state' = 'ask' and r->'maybe'->0->>'id' = t1::text and r->'maybe'->0->>'why' = 'Same name' and (r->'maybe'->0->>'here')::boolean and (select count(*) from public.crm_contacts) = c0);
  perform pg_temp.ck('by number, and by business', public.agent_professional_make('trade', null, '{"name":"Rbpro Other","phone":"+64 21 999 9003","trades":["Painters"]}')->'maybe'->0->>'why' = 'Same number' and public.agent_professional_make('trade', null, '{"business":"rbpro beam builders","trades":["Painters"]}')->'maybe'->0->>'why' = 'Same business'
     and public.agent_professional_make('trade', null, '{"name":"Rbpro Other","email":"gus.rbpro@example.com","trades":["Painters"]}')->'maybe'->0->>'why' = 'Same email');
  r := public.agent_professional_make('trade', null, jsonb_build_object('name', 'x', 'trades', '["Painters"]'::jsonb, 'contact', t1));
  perform pg_temp.ck('yes, them: one person with every trade', r->>'state' = 'there' and r->'row'->'trades' = '["Builders", "Painters", "Roofers"]' and (r->'row'->>'starred')::boolean and (select count(*) from public.crm_contacts) = c0 and (select display_name from public.crm_contacts where id = t1) = 'Rbpro Gus Beam');
  r := public.agent_professional_make('trade', null, '{"name":"Rbpro Gus Beam","trades":["Curtains"],"fresh":true,"key":"rbpro-key-3"}'); t2 := (r->>'contact_id')::uuid;
  perform pg_temp.ck('no, somebody else', r->>'state' = 'made' and t2 <> t1);
  perform pg_temp.ck('an email on somebody else''s record is said, and nothing is kept', pg_temp.no('select public.agent_professional_make(''trade'', null, ''{"name":"Rbpro Hana","email":"gus.rbpro@example.com","trades":["Designers"],"fresh":true}'')') = 'That email is on Rbpro Gus Beam''s record' and not exists (select 1 from public.crm_contacts where display_name = 'Rbpro Hana'));
  r := public.agent_professional_make('trade', null, '{"business":"Rbpro Drapes Limited","trades":["Curtains"]}'); t3 := (r->>'contact_id')::uuid;
  perform pg_temp.ck('a business with no name', (select kind = 'company' and display_name = 'Rbpro Drapes Limited' from public.crm_contacts where id = t3));
  perform pg_temp.ck('refusals in words', pg_temp.no('select public.agent_professional_make(''trade'', null, ''{"trades":["Builders"]}'')') like 'Add their name%' and pg_temp.no('select public.agent_professional_make(''trade'', null, ''{"name":"Rbpro I"}'')') like 'Choose what they do%'
     and pg_temp.no('select public.agent_professional_make(''trade'', null, ''{"name":"Rbpro I","email":"no","trades":["a"]}'')') like 'Check the email%' and pg_temp.no('select public.agent_professional_make(''trade'', null, ''{"name":"Rbpro I","phone":"none","trades":["a"]}'')') like 'That doesn''t look%'
     and pg_temp.no('select public.agent_professional_make(''trade'', null, ''{"name":"Rbpro I","key":"!","trades":["a"]}'')') like 'That key%' and pg_temp.no('select public.agent_professional_make(''trade'', null, ''{"name":"Rbpro I","trades":"a"}'')') like 'The trades must%');
  perform pg_temp.ck('a lawyer isn''t made a trade, nor a trade a lawyer', pg_temp.no(format('select public.agent_professional_make(''trade'', null, ''{"name":"x","trades":["a"],"contact":"%s"}'')', p1)) like '%already here as a lawyer on the register' and pg_temp.no(format('select public.agent_professional_make(''lawyer'', %L, ''{"contact":"%s"}'')', l3, t1)) like '%Take them off Trades first'
     and pg_temp.no(format('select public.agent_professional_make(''lawyer'', %L, ''{"contact":"%s"}'')', l3, p1)) like '%already here as a lawyer on the register' and not exists (select 1 from public.professionals where lawyer_id = l3));

  -- 6. someone on record already: asked, then joined to their register row
  insert into public.crm_contacts (kind, display_name, notes) values ('person', 'Rbpro Cass Vellum', 'Met at the bowls club') returning id into v;
  r := public.agent_professional_make('lawyer', l3, '{"starred":true}');
  perform pg_temp.ck('asked first', r->>'state' = 'ask' and jsonb_array_length(r->'maybe') = 1 and r->'maybe'->0->>'id' = v::text and not exists (select 1 from public.professionals where lawyer_id = l3));
  r := public.agent_professional_make('lawyer', l3, jsonb_build_object('starred', true, 'contact', v));
  perform pg_temp.ck('then the one person', r->>'state' = 'made' and (r->>'contact_id')::uuid = v and (r->'row'->>'starred')::boolean and (select notes from public.crm_contacts where id = v) = 'Met at the bowls club');
  perform pg_temp.ck('someone not there', pg_temp.no(format('select public.agent_professional_make(''lawyer'', %L, ''{"contact":"%s"}'')', l4, gen_random_uuid())) = 'Person not found' and pg_temp.no(format('select public.agent_professional_make(''lawyer'', %L, ''{"contact":"nobody"}'')', l4)) = 'Person not found');

  -- 7. star off and on, his line, the order, and Undo
  r := public.agent_professional_order(array[p2, v, p1]);
  perform pg_temp.ck('placed', (r->>'placed')::int = 3 and (select array_agg(w.contact_id order by w.position) from public.professionals w where w.contact_id in (p1, p2, v)) = array[p2, v, p1]);
  r := public.agent_professional_save(p2, '{"starred":false}');
  perform pg_temp.ck('star off, with how it was', not (r->'row'->>'starred')::boolean and r->'row'->'position' = 'null'::jsonb and (r->'before'->>'starred')::boolean and (r->'before'->>'position')::int = 1);
  r := public.agent_professional_save(p2, jsonb_build_object('starred', r->'before'->'starred', 'position', r->'before'->'position', 'why', r->'before'->'why'));
  perform pg_temp.ck('and put back', (r->'row'->>'starred')::boolean and (r->'row'->>'position')::int = 1);
  perform pg_temp.ck('odd orders', pg_temp.no(format('select public.agent_professional_order(array[%L, %L]::uuid[])', p1, p1)) like 'That isn''t an order' and pg_temp.no('select public.agent_professional_order(''{}'')') like 'That isn''t an order' and pg_temp.no('select public.agent_professional_order(null)') like 'That isn''t an order' and pg_temp.no(format('select public.agent_professional_save(%L, ''{"position":0}'')', p1)) like 'That isn''t a place%');
  r := public.agent_professional_order(array[t2, p1]); perform pg_temp.ck('one not starred is never placed', (r->>'placed')::int = 1 and (select position is null from public.professionals where contact_id = t2));
  perform pg_temp.ck('a long line', pg_temp.no(format('select public.agent_professional_save(%L, %L)', p1, jsonb_build_object('why', repeat('a', 301)))) like 'That is too long%');
  perform pg_temp.ck('a lawyer''s work is the register''s', pg_temp.no(format('select public.agent_professional_save(%L, ''{"trades":["a"]}'')', p1)) like 'Their work%' and pg_temp.no(format('select public.agent_professional_save(%L, ''{"business":"a"}'')', p1)) like 'Where they work%');
  perform pg_temp.ck('no trade at all', pg_temp.no(format('select public.agent_professional_save(%L, ''{"trades":[]}'')', t1)) like 'Choose at least one%');
  r := public.agent_professional_save(t1, '{"off":true}');
  perform pg_temp.ck('a trade taken off stays in People', r->'row' = 'null'::jsonb and exists (select 1 from public.crm_contacts where id = t1 and archived_at is null) and not exists (select 1 from public.professionals where contact_id = t1));
  b := r->'before'; r := public.agent_professional_make('trade', null, jsonb_build_object('contact', t1, 'trades', b->'trades', 'why', b->'why', 'starred', b->'starred', 'position', b->'position'));
  perform pg_temp.ck('and undone', (r->>'contact_id')::uuid = t1 and r->'row'->'trades' = b->'trades' and (r->'row'->>'starred')::boolean);
  r := public.agent_professional_save(p1, '{"off":true}'); perform pg_temp.ck('a lawyer only loses the star and the line', r->'row'->>'contact_id' = p1::text and not (r->'row'->>'starred')::boolean and r->'row'->>'why' = '');
  perform public.agent_professional_save(p1, '{"starred":true,"why":"Quick and kind"}');
  perform pg_temp.ck('someone who isn''t one', pg_temp.no(format('select public.agent_professional_save(%L, ''{"starred":true}'')', gen_random_uuid())) = 'Person not found' and public.agent_professional(gen_random_uuid()) is null);

  -- 8. a trade renamed for everyone, a standard one and his own, and back
  r := public.agent_trade_rename('Builders', 'Rbpro makers');
  perform pg_temp.ck('a standard one', (r->>'people')::int >= 1 and pg_temp.row('p:' || t1)->'trades' = '["Painters", "Rbpro makers", "Roofers"]' and public.agent_professionals()->'trades' @> '[{"item":"Builders","hidden":true},{"item":"Rbpro makers","hidden":false}]');
  perform public.agent_trade_rename('Rbpro makers', 'Builders');
  perform pg_temp.ck('and back', pg_temp.row('p:' || t1)->'trades' = '["Builders", "Painters", "Roofers"]' and not public.agent_professionals()->'trades' @> '[{"item":"Builders"}]' and not public.agent_professionals()->'trades' @> '[{"item":"Rbpro makers"}]');
  perform public.agent_tap_extra('trades', 'Rbpro tilers', true); perform public.agent_professional_save(t2, '{"trades":["Rbpro tilers","Curtains"]}'); perform public.agent_trade_rename('Rbpro tilers', 'Rbpro tiling');
  perform pg_temp.ck('his own', pg_temp.row('p:' || t2)->'trades' = '["Curtains", "Rbpro tiling"]' and public.agent_professionals()->'trades' @> '[{"item":"Rbpro tiling"}]' and not public.agent_professionals()->'trades' @> '[{"item":"Rbpro tilers"}]');

  perform pg_temp.ck('never onto one already there', pg_temp.no('select public.agent_trade_rename(''Rbpro tiling'', ''roofers'')') like 'You already have%' and pg_temp.row('p:' || t2)->'trades' = '["Curtains", "Rbpro tiling"]');

  -- 9. agents' details: only from a page that may be used; kept with where they were then; his own wins
  perform pg_temp.ck('a site nobody has read is refused', not public.professional_page_ok('https://www.rbpro-realty.example.com/team'));
  perform public.agent_professional_site('https://www.Example.com/terms', true, td, 'Made up');
  b := jsonb_build_object('format', 'mre.agents/1', 'rows', jsonb_build_array(
    jsonb_build_object('licensee_id', a1, 'agency_id', of1, 'phone', '021 999 9004', 'email', 'Edie.rbpro@example.com', 'page', 'https://www.rbpro-realty.example.com/team', 'read_on', td), jsonb_build_object('licensee_id', a2, 'agency_id', of2, 'phone', '03 999 9200', 'page', 'https://www.ljhooker.co.nz/team', 'read_on', td),
    jsonb_build_object('licensee_id', a2, 'agency_id', of2, 'phone', '03 999 9200', 'page', 'https://www.trademe.co.nz/a/b', 'read_on', td), jsonb_build_object('licensee_id', a2, 'agency_id', of2, 'phone', '03 999 9200', 'page', 'https://portal.rea.govt.nz', 'read_on', td), jsonb_build_object('licensee_id', gen_random_uuid(), 'agency_id', of2, 'phone', '03 999 9200', 'page', 'https://a.example.com', 'read_on', td),
    jsonb_build_object('licensee_id', a2, 'agency_id', of2, 'phone', '03 999 9200', 'page', 'https://a.example.com', 'read_on', td + 2), jsonb_build_object('licensee_id', a2, 'agency_id', of2, 'page', 'https://a.example.com', 'read_on', td), jsonb_build_object('licensee_id', a2, 'agency_id', of2, 'email', 'nope', 'page', 'https://a.example.com', 'read_on', td), '7'::jsonb, jsonb_build_object('licensee_id', a2, 'phone', '03 999 9200', 'page', 'https://a.example.com', 'read_on', td), jsonb_build_object('licensee_id', a2, 'agency_id', gen_random_uuid(), 'phone', '03 999 9200', 'page', 'https://a.example.com', 'read_on', td)));
  r := public.agent_details_file(b);
  perform pg_temp.ck('one filed, ten skipped, each with why', (r->>'filed')::int = 1 and jsonb_array_length(r->'skipped') = 10 and (select count(*) from jsonb_array_elements(r->'skipped') s where s->>'why' = 'no office it was read for') = 2 and (select count(*) from jsonb_array_elements(r->'skipped') s where s->>'why' = 'not a page these can come from') = 3);
  perform pg_temp.ck('sent again: the same', (public.agent_details_file(b)->>'same')::int = 1);
  r := pg_temp.row('a:' || a1); perform pg_temp.ck('shown, with the page and the day', r->>'phone' = '021 999 9004' and r->>'email' = 'edie.rbpro@example.com' and r->'details'->>'read_on' = td::text and not r->'details' ? 'was_at');
  r := public.agent_details_file(jsonb_set(b, '{rows}', jsonb_build_array(b->'rows'->0 || jsonb_build_object('read_on', td - 3, 'phone', '021 999 9999')))); perform pg_temp.ck('an older reading never wins', r->'skipped'->0->>'why' = 'a newer reading is here already');
  update public.licensees set agency_id = of2 where id = a1; r := pg_temp.row('a:' || a1);
  perform pg_temp.ck('moved since: never shown as current', r->>'phone' = '' and r->>'email' = '' and r->'details'->>'was_at' = 'Rbpro Realty, North' and r->'details'->>'old_phone' = '021 999 9004');
  r := public.agent_details_set(a1, '{"phone":"027 999 9005"}'); r2 := pg_temp.row('a:' || a1); perform pg_temp.ck('his own', r2->>'phone' = '027 999 9005' and (r2->>'typed')::boolean and r->'before' = '{"phone":null,"email":null}');
  update public.licensees set agency_id = of1 where id = a1; perform public.agent_details_file(jsonb_set(b, '{rows,0,phone}', '"021 999 9010"')); r := pg_temp.row('a:' || a1);
  perform pg_temp.ck('his own wins over a new reading, field by field', r->>'phone' = '027 999 9005' and r->>'email' = 'edie.rbpro@example.com');
  perform public.agent_details_set(a1, '{"phone":null}'); perform pg_temp.ck('and off again', pg_temp.row('a:' || a1)->>'phone' = '021 999 9010' and not (pg_temp.row('a:' || a1)->>'typed')::boolean);
  perform pg_temp.ck('odd ones refused', pg_temp.no(format('select public.agent_details_set(%L, ''{"email":"x"}'')', a1)) like 'That doesn''t%' and pg_temp.no(format('select public.agent_details_set(%L, ''{}'')', a1)) = 'Nothing to save' and pg_temp.no(format('select public.agent_details_set(%L, ''{"phone":"1"}'')', gen_random_uuid())) like 'That agent%' and pg_temp.no('select public.agent_details_file(''{"format":"x"}'')') like 'That isn''t a batch%');
  foreach x in array array['https://rbpro.example.com/x', 'https://example.com?b=1'] loop perform pg_temp.ck('page ' || x, public.professional_page_ok(x)); end loop;
  foreach x in array array['', 'ftp://a.example.com', 'https://LJHooker.co.nz', 'https://x.pb.co.nz/', 'http://trademe.co.nz?x', 'javascript:alert(1)', 'https://a.example.com/"><b>', 'https://u@trademe.co.nz/', 'https://a', 'https://notexample.com/x', 'https://example.com.rbpro.test/', 'https://www.ljhooker.com.au/x', 'https://web.archive.org/web/https://example.com', 'https://u@example.com/'] loop perform pg_temp.ck('page refused ' || x, not public.professional_page_ok(x)); end loop;

  perform public.agent_professional_site('no.example.com', false, td, ''); perform pg_temp.ck('a no under a yes is a no', not public.professional_page_ok('https://x.no.example.com/') and public.professional_page_ok('https://x.example.com/'));
  perform pg_temp.ck('odd sites', pg_temp.no('select public.agent_professional_site(''co.nz'', true, current_date - 1, '''')') like 'That isn''t a website' and pg_temp.no('select public.agent_professional_site(''a.example.com'', null, current_date - 1, '''')') like 'Say whether%');
  r := public.agent_details_file(jsonb_build_object('format', 'mre.agents/1', 'rows', jsonb_build_array(jsonb_build_object('licensee_id', a2, 'agency_id', of1, 'phone', '021 999 9020', 'page', 'https://a.example.com', 'read_on', td)))); r2 := pg_temp.row('a:' || a2);
  perform pg_temp.ck('read at the old office, filed after the move: from the old one', r2->>'phone' = '' and r2->'details'->>'was_at' = 'Rbpro Realty, North');
  perform public.agent_details_file(jsonb_build_object('format', 'mre.agents/1', 'rows', jsonb_build_array(jsonb_build_object('licensee_id', a2, 'agency_id', of2, 'phone', '021 999 9020', 'email', 'finn.rbpro@example.com', 'page', 'https://a.example.com', 'read_on', td))));
  r := public.agent_professional_make('agent', a2, '{"why":"Sound"}'); v := (r->>'contact_id')::uuid;
  perform pg_temp.ck('an agent''s profile: work email and mobile on them as found', (select count(*) from public.crm_contact_methods m where m.contact_id = v and m.got = 'found' and m.found_where = 'Rbpro Realty''s website') = 2 and r->'row'->>'phone' = '021 999 9020');
  update public.licensees set agency_id = of1 where id = a2; r := pg_temp.row('a:' || a2); perform pg_temp.ck('they move agency: the copies on them are not shown as current either', r->>'phone' = '' and r->>'email' = '' and r->'details'->>'was_at' = 'Rbpro Realty, South');
  perform public.agent_contact_method(v, '{"kind":"mobile","value":"021 999 9021","got":"given"}'); perform pg_temp.ck('one they gave him is', pg_temp.row('a:' || a2)->>'phone' = '021 999 9021');
  update public.licensees set agency_id = of2 where id = a2; perform public.agent_details_set(a2, '{"phone":"021 999 9021"}');
  update public.crm_contact_methods set opted_out_at = now() where contact_id = v and value_norm in ('0219999021', 'finn.rbpro@example.com'); r := pg_temp.row('a:' || a2);
  perform pg_temp.ck('opted out: not the one he typed, nor the website''s', r->>'phone' = '' and r->>'email' = '');
  update public.licensees set agency_id = of1 where id = a2; perform pg_temp.ck('nor as an old one', pg_temp.row('a:' || a2)->'details'->>'old_email' = '' and pg_temp.row('a:' || a2)->'details'->>'old_phone' = '021 999 9020');
  update public.crm_contacts set status = 'deceased' where id = v; r := pg_temp.row('a:' || a2); perform pg_temp.ck('an agent who has died', r->>'phone' = '' and not r->'details' ? 'old_phone' and (r->>'no_contact')::boolean); update public.crm_contacts set status = 'active' where id = v;

  end if; if part in (0, 2) then
  if part = 2 then   -- what the first piece left behind that these need
    perform public.agent_professional_site('https://www.Example.com/terms', true, td, 'Made up'); p3 := (public.agent_professional_make('agent', a1)->>'contact_id')::uuid;
    t1 := (public.agent_professional_make('trade', null, '{"name":"Rbpro Gus Beam","business":"Rbpro Beam Builders","phone":"021 999 9003","email":"Gus.rbpro@example.com","trades":["Builders","Painters","Roofers"],"starred":true}')->>'contact_id')::uuid;
    t2 := (public.agent_professional_make('trade', null, '{"name":"Rbpro Gus Beam","trades":["Curtains","Rbpro tiling"],"fresh":true}')->>'contact_id')::uuid; t3 := (public.agent_professional_make('trade', null, '{"business":"Rbpro Drapes Limited","trades":["Curtains"]}')->>'contact_id')::uuid;
    insert into public.crm_contacts (kind, display_name) values ('person', 'Rbpro Cass Vellum') returning id into v; perform public.agent_professional_make('lawyer', l3, jsonb_build_object('starred', true, 'contact', v)); perform public.agent_professional_order(array[p2, v, p1]);
  end if;
  -- 10. specialities: filed, ticked through his own correction, turned down for good
  b := jsonb_build_object('format', 'mre.areas/1', 'rows', jsonb_build_array(jsonb_build_object('lawyer_id', l2, 'area', 'Employment', 'page', 'https://rbpro.example.com/people', 'read_on', td), jsonb_build_object('lawyer_id', l2, 'area', 'Trusts & estates', 'page', 'https://rbpro.example.com/people', 'read_on', td),
    jsonb_build_object('lawyer_id', l1, 'area', 'family', 'page', 'https://rbpro.example.com/people', 'read_on', td), jsonb_build_object('lawyer_id', l2, 'area', 'employment', 'page', 'https://rbpro.example.com/people', 'read_on', td)));
  r := public.agent_area_ideas_file(b); perform pg_temp.ck('two to look at', (r->>'filed')::int = 2 and r->'skipped'->0->>'why' = 'they list it already' and r->'skipped'->1->>'why' = 'here already' and jsonb_array_length(pg_temp.row('l:' || l2)->'ideas') = 2 and pg_temp.row('l:' || l2)->'areas' = '[]');
  perform public.agent_area_idea((select id from public.lawyer_area_ideas where lawyer_id = l2 and area = 'Employment'), true); perform public.agent_area_idea((select id from public.lawyer_area_ideas where lawyer_id = l2 and area = 'Trusts & estates'), false);
  r := pg_temp.row('l:' || l2); perform pg_temp.ck('ticked and turned down', r->'areas' = '["Employment"]' and r->'ideas' = '[]' and (select areas from public.lawyers where id = l2) = '{}');
  r := public.agent_area_ideas_file(b); perform pg_temp.ck('never offered again', (r->>'filed')::int = 0 and r->'skipped'->1->>'why' = 'turned down before');
  perform public.agent_directory_refresh(jsonb_build_object('format', 'mre.directory/1', 'list', 'lawyers', 'source', 'nzls', 'full', false, 'gathered_on', td, 'rows', jsonb_build_array(jsonb_build_object('name', 'Rbpro Bede Ink', 'firm', 'Rbpro Quill Law', 'phone', '021 999 9002', 'email', 'bede.rbpro@example.com', 'address', '9 Rbpro Lane'))));
  r := pg_temp.row('l:' || l2); perform pg_temp.ck('a refresh keeps the star, the order and the speciality', r->'areas' = '["Employment"]' and (r->>'starred')::boolean and (r->>'position')::int = 1 and r->>'address' = '9 Rbpro Lane' and r->'moved' = 'null'::jsonb);
  perform public.agent_area_idea((select id from public.lawyer_area_ideas where lawyer_id = l2 and area = 'Employment'), null); r := pg_temp.row('l:' || l2);
  perform pg_temp.ck('undone', r->'areas' = '[]' and jsonb_array_length(r->'ideas') = 1 and not exists (select 1 from public.directory_corrections c where c.record_id = l2 and c.cleared_at is null));

  perform public.agent_directory_correct('lawyer', l2, 'areas', '["Employment"]'); perform pg_temp.ck('one they list by now isn''t offered', pg_temp.row('l:' || l2)->'ideas' = '[]');
  perform public.agent_area_idea((select id from public.lawyer_area_ideas where lawyer_id = l2 and area = 'Employment'), true); perform public.agent_area_idea((select id from public.lawyer_area_ideas where lawyer_id = l2 and area = 'Employment'), null);
  perform pg_temp.ck('undoing a tick never takes off what was there already', pg_temp.row('l:' || l2)->'areas' = '["Employment"]'); perform public.agent_directory_uncorrect('lawyer', l2, 'areas');
  perform pg_temp.ck('ideas only from a page that may be used', public.agent_area_ideas_file(jsonb_set(b, '{rows}', jsonb_build_array(b->'rows'->0 || '{"area":"Tax","page":"https://unread.example.org/"}'::jsonb)))->'skipped'->0->>'why' = 'not a page these can come from');

  -- 11. a starred lawyer moves firm, then leaves the register, then comes back as a new entry
  update public.lawyers set firm_id = f2 where id = l1; r := pg_temp.row('l:' || l1);
  perform pg_temp.ck('moved: said once', r->'moved'->>'was' = 'Rbpro Quill Law' and r->'moved'->>'now' = 'Rbpro Vellum and Co' and not (r->'moved'->>'gone')::boolean);
  r := public.agent_professional_save(p1, '{"starred":false}'); perform public.agent_professional_save(p1, jsonb_build_object('undo', r->'before')); perform pg_temp.ck('star off and undone: still said', pg_temp.row('l:' || l1)->'moved'->>'was' = 'Rbpro Quill Law' and (pg_temp.row('l:' || l1)->>'position')::int is not distinct from (r->'before'->>'position')::int);
  update public.lawyers set email = 'alma.moved.rbpro@example.com', phone = '021 999 9030' where id = l1; r := pg_temp.row('l:' || l1); perform pg_temp.ck('the register''s new email and mobile beat the copy', r->>'email' = 'alma.moved.rbpro@example.com' and r->>'phone' = '021 999 9030');
  perform public.agent_directory_correct('lawyer', l1, 'email', '"alma.his.rbpro@example.com"'); perform pg_temp.ck('and his own correction beats both', pg_temp.row('l:' || l1)->>'email' = 'alma.his.rbpro@example.com'); perform public.agent_directory_uncorrect('lawyer', l1, 'email');
  perform public.agent_professional_save(p1, '{"seen":true}'); perform pg_temp.ck('seen', pg_temp.row('l:' || l1)->'moved' = 'null'::jsonb);
  update public.lawyers set gone_at = now() where id in (l1, l4); r := pg_temp.row('l:' || l1);
  perform pg_temp.ck('left the register: still his, and said', (r->>'gone')::boolean and (r->'moved'->>'gone')::boolean and (r->>'starred')::boolean and pg_temp.row('l:' || l4) is null);
  perform public.agent_professional_save(p1, '{"seen":true}'); update public.lawyers set gone_at = now() + interval '1 day' where id = l1; perform pg_temp.ck('back, and left again: said again', (pg_temp.row('l:' || l1)->'moved'->>'gone')::boolean);
  perform public.agent_directory_correct('lawyer', l1, 'areas', '["Family", "Property", "Trusts"]'); insert into public.lawyer_area_ideas (lawyer_id, area, page_url, read_on, filed_by, answer, answered_at) values (l1, 'Tax', 'https://a.example.com', td, 'x', false, now());
  perform pg_temp.ck('nobody is made for one that left', pg_temp.no(format('select public.agent_professional_make(''lawyer'', %L)', l4)) like 'They are no longer on the register%');
  insert into public.lawyers (name, firm_id, email, source, first_seen, last_seen) values ('Rbpro Alma Quill', f2, 'alma.new.rbpro@example.com', 'nzls', td, td) returning id into l4;
  r := public.agent_professional_make('lawyer', l4, '{"starred":true}'); perform pg_temp.ck('a new entry for them asks', r->>'state' = 'ask' and r->'maybe'->0->>'id' = p1::text);
  r := public.agent_professional_make('lawyer', l4, jsonb_build_object('contact', p1)); perform pg_temp.ck('his ticks and his noes go with them', r->'row'->'areas' = '["Family", "Property", "Trusts"]' and (select lawyer_id = l4 from public.lawyer_area_ideas where area = 'Tax' and answer = false and lawyer_id in (l1, l4)));
  perform pg_temp.ck('and is joined to the same person, star and line kept', r->>'state' = 'there' and (r->'row'->>'starred')::boolean and r->'row'->>'why' = 'Quick and kind' and r->'row'->>'lawyer_id' = l4::text and r->'row'->'moved' = 'null'::jsonb and not (r->'row'->>'gone')::boolean and pg_temp.row('l:' || l1) is null);

  -- 12. do not contact and opted out
  update public.crm_contact_methods set opted_out_at = now() where contact_id = p1 and kind = 'email'; update public.lawyers set phone = '' where id = l4; r := pg_temp.row('l:' || l4); perform pg_temp.ck('an email they opted out of is never shown, not from the register either', r->>'email' = '' and r->>'phone' = '03 999 9100');
  update public.crm_contacts set status = 'do_not_contact' where id = p1; r := pg_temp.row('l:' || l4); perform pg_temp.ck('do not contact', r->>'email' = '' and r->>'phone' = '' and (r->>'no_contact')::boolean);
  update public.crm_contacts set status = 'deceased' where id = p1; perform pg_temp.ck('died', pg_temp.row('l:' || l4)->>'phone' = '' and (pg_temp.row('l:' || l4)->>'no_contact')::boolean);
  update public.crm_contacts set status = 'do_not_contact' where id = t1; r := pg_temp.row('p:' || t1); perform pg_temp.ck('do not contact, a trade', r->>'phone' = '' and r->>'email' = '' and (r->>'no_contact')::boolean); update public.crm_contacts set status = 'active' where id = t1;
  update public.crm_contact_methods set opted_out_at = now() where contact_id = t1; r := pg_temp.row('p:' || t1); perform pg_temp.ck('opted out, a trade', r->>'phone' = '' and r->>'email' = ''); update public.crm_contact_methods set opted_out_at = null where contact_id = t1;
  update public.crm_contact_methods set bounced_at = now() where contact_id = t1 and kind = 'email'; perform pg_temp.ck('bounced', pg_temp.row('p:' || t1)->>'email' = ''); update public.crm_contact_methods set bounced_at = null where contact_id = t1;
  update public.crm_contacts set status = 'active' where id = p1;
  -- a register row with no profile, whose email or mobile belongs to somebody on record who said no
  insert into public.lawyers (name, firm_id, email, phone, source, first_seen, last_seen) values ('Rbpro Nell Shut', f2, 'nell.rbpro@example.com', '021 999 9040', 'nzls', td, td) returning id into l1;
  insert into public.crm_contacts (kind, display_name, status) values ('person', 'Rbpro Nell Shut', 'do_not_contact') returning id into v; insert into public.crm_contact_methods (contact_id, kind, value) values (v, 'email', 'Nell.rbpro@example.com'), (v, 'mobile', '+64 21 999 9040');
  r := pg_temp.row('l:' || l1); perform pg_temp.ck('closed for someone on record, closed on the register row', r->>'email' = '' and r->>'phone' = '03 999 9100');
  update public.crm_contacts set status = 'archived', archived_at = now(), archived_by = 'x' where id = v; update public.crm_contact_methods set opted_out_at = now() where contact_id = v;
  r := public.agent_professional_make('lawyer', l1, '{"starred":true}'); perform pg_temp.ck('someone he archived is asked about too', r->>'state' = 'ask' and (r->'maybe'->0->>'archived')::boolean and r->'maybe'->0->>'id' = v::text);
  perform pg_temp.ck('and has to be brought back first', pg_temp.no(format('select public.agent_professional_make(''lawyer'', %L, ''{"contact":"%s"}'')', l1, v)) like 'You archived%');
  r := public.agent_professional_make('lawyer', l1, '{"fresh":true}'); perform pg_temp.ck('somebody else: made without the closed email or mobile', r->>'state' = 'made' and not exists (select 1 from public.crm_contact_methods where contact_id = (r->>'contact_id')::uuid) and r->'row'->>'email' = '');

  -- 13. archived, and back
  perform public.agent_person_archive(p1); r := pg_temp.row('l:' || l4); perform pg_temp.ck('archived: a register row again', r->'contact_id' = 'null'::jsonb and not (r->>'starred')::boolean and r->>'archived' = p1::text and r->>'phone' = '' and r->>'email' = '');
  perform pg_temp.ck('and not one to set', pg_temp.no(format('select public.agent_professional_save(%L, ''{"starred":true}'')', p1)) = 'Person not found');
  r := public.agent_professional_make('lawyer', l4, '{"starred":true}'); perform pg_temp.ck('starred again: he brings them back himself', r->>'state' = 'archived' and r->>'contact_id' = p1::text and (select archived_at is not null from public.crm_contacts where id = p1));
  perform public.agent_person_restore(p1); r := public.agent_professional_make('lawyer', l4, '{"starred":true}'); perform pg_temp.ck('then the same person', r->>'state' = 'there' and (r->>'contact_id')::uuid = p1 and (r->'row'->>'starred')::boolean and (select archived_at is null from public.crm_contacts where id = p1));

  -- that isn't them after all
  update public.crm_contact_methods set opted_out_at = null where contact_id = p2; r := public.agent_professional_save(p2, '{"apart":true}');
  perform pg_temp.ck('apart: the register row is on its own, their copies gone, the person kept', r->'row' = 'null'::jsonb and pg_temp.row('l:' || l2)->'contact_id' = 'null'::jsonb and not exists (select 1 from public.crm_contact_methods where contact_id = p2) and exists (select 1 from public.crm_contacts where id = p2 and archived_at is null));
  r := public.agent_professional_save(p2, jsonb_build_object('undo', r->'before')); perform pg_temp.ck('and undone', r->'row'->>'lawyer_id' = l2::text and (r->'row'->>'starred')::boolean and (r->'row'->>'position')::int = 1 and (select count(*) from public.crm_contact_methods where contact_id = p2) = 2);
  perform pg_temp.ck('odd undos', pg_temp.no(format('select public.agent_professional_save(%L, ''{"undo":{"contact_id":"%s"}}'')', p2, p1)) like 'That can''t be undone' and pg_temp.no(format('select public.agent_professional_save(%L, %L)', p2, jsonb_build_object('undo', r->'before' || jsonb_build_object('kind', 'agent')))) like 'That can''t be undone' and pg_temp.no(format('select public.agent_professional_save(%L, ''{"apart":true}'')', t1)) like 'A trade isn''t%');
  r := public.agent_professional_save(t1, '{"off":true}'); r := public.agent_professional_save(t1, jsonb_build_object('undo', r->'before')); perform pg_temp.ck('a trade taken off, undone in one', (r->'row'->>'starred')::boolean and r->'row'->'trades' = '["Builders", "Painters", "Roofers"]');
  perform pg_temp.ck('a registered person is never offered as somebody else', not exists (select 1 from jsonb_array_elements(public.professional_maybe('lawyer', 'Rbpro Bede Ink', '', 'bede.rbpro@example.com', '')) e where e->>'id' = p2::text));

  -- 14. joining two people: the check for doubles, and "Same person?"
  perform pg_temp.ck('every pointer to a person is on the list', not exists (select 1 from pg_constraint o join pg_class c on c.oid = o.conrelid join pg_attribute a on a.attrelid = c.oid and a.attnum = any (o.conkey) where o.contype = 'f' and o.confrelid = 'public.crm_contacts'::regclass and c.relnamespace = 'public'::regnamespace
     and c.relname <> 'crm_contacts' and not exists (select 1 from public.double_known('person') d where d.col = c.relname || '.' || a.attname)) and (select count(*) from public.double_known('person') d where d.col = 'professionals.contact_id' and d.does = 'moves') = 1);
  insert into public.crm_contact_methods (contact_id, kind, value) values (t2, 'mobile', '021 999 9003');
  r := public.agent_double_get('person', t1, t2); perform pg_temp.ck('he is told it moves', r->>'state' = 'ready' and r->>'stop' = '' and (r->'a'->'keep'->'moves') ? 'their place in Professionals');
  perform public.agent_professional_save(t2, '{"why":"Neat work"}'); perform public.agent_professional_save(t1, '{"why":"On time"}');
  perform pg_temp.ck('a change since he looked is seen', public.agent_person_double_join(t2, t1, r->>'seen')->>'state' = 'changed');
  r := public.agent_double_get('person', t1, t2); r := public.agent_person_double_join(t2, t1, r->>'seen'); r2 := public.agent_professional(t2);
  perform pg_temp.ck('joined: every trade, the star and his line', r->>'state' = 'joined' and r2->'trades' = '["Builders", "Curtains", "Painters", "Rbpro tiling", "Roofers"]' and (r2->>'starred')::boolean and r2->>'why' = 'Neat work' and (select notes from public.crm_contacts where id = t2) like '%what you said of their work: On time.%'
     and (select custom->'professional'->>'why' = 'On time' from public.crm_contacts where id = t1) and not exists (select 1 from public.professionals where contact_id = t1));
  update public.crm_contact_methods set opted_out_at = null where contact_id = p1; insert into public.crm_contact_methods (contact_id, kind, value) values (p1, 'mobile', '021 999 9002');
  r := public.agent_double_get('person', p1, p2); perform pg_temp.ck('two lawyers on the register can''t be one', r->>'stop' like 'These two can''t be joined%two different people on the registers%' and pg_temp.no(format('select public.person_join_carry(%L, %L)', p1, p2)) like 'These two can''t be joined. They are two different people%');
  -- "Same person?" from a file: the newer record, a trade, onto a plain person
  insert into public.crm_contacts (kind, display_name) values ('person', 'Rbpro Ivy Thread') returning id into v;
  r := public.agent_professional_make('trade', null, '{"name":"Rbpro Ivy Thread","trades":["Curtains"],"fresh":true,"starred":true}'); pr := (r->>'contact_id')::uuid;
  l1 := gen_random_uuid();
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (pr, 'met', l1, 'new', 'Same name', v) returning id into l2;
  perform public.agent_person_link_resolve(l2, true);
  perform pg_temp.ck('Same person carries it', (select w.contact_id = v and w.starred_at is not null and w.trades = '{Curtains}' from public.professionals w where w.trades = '{Curtains}' and w.contact_id in (v, pr)) and (select archived_at is not null from public.crm_contacts where id = pr));
  -- a register's person and a trade
  r := public.agent_professional_make('trade', null, '{"name":"Rbpro Joss","trades":["Curtains"]}'); perform pg_temp.ck('one on a register and a trade', pg_temp.no(format('select public.person_join_carry(%L, %L)', r->>'contact_id', p2)) like '%Take that one off Trades first%');
  perform public.agent_professional_save((r->>'contact_id')::uuid, '{"starred":true}'); perform pg_temp.ck('told the star would go, onto an agent', public.professional_join_says((r->>'contact_id')::uuid, p3) like '%the star goes%' and public.professional_join_says(p2, t2) = '');
  -- one that has left the register gives way
  update public.lawyers set gone_at = now() where id = l4; perform public.person_join_carry(p1, p2);
  perform pg_temp.ck('one who has left gives way', (select count(*) = 1 and bool_and(w.lawyer_id = (select id from public.lawyers where name = 'Rbpro Bede Ink') and w.starred_at is not null) from public.professionals w where w.contact_id in (p1, p2)));

  -- a starred lawyer who has left, joined onto an agent: the agent, with no star
  insert into public.lawyers (name, email, source, first_seen, last_seen) values ('Rbpro Olive Reed', '', 'nzls', td, td) returning id into l4; r := public.agent_professional_make('lawyer', l4, '{"starred":true,"fresh":true}'); update public.lawyers set gone_at = now() where id = l4;
  perform public.person_join_carry(p3, (r->>'contact_id')::uuid);
  perform pg_temp.ck('a lawyer who left, now an agent: no star', (select w.licensee_id = a1 and w.starred_at is null and w.lawyer_id is null from public.professionals w where w.contact_id = (r->>'contact_id')::uuid));
  perform pg_temp.ck('nothing filed for one that left', public.agent_area_ideas_file(jsonb_build_object('format', 'mre.areas/1', 'rows', jsonb_build_array(jsonb_build_object('lawyer_id', l4, 'area', 'Tax', 'page', 'https://a.example.com', 'read_on', td))))->'skipped'->0->>'why' = 'no longer on the register');
  update public.licensees set gone_at = now() where id = a2; perform pg_temp.ck('nor for an agent', public.agent_details_file(jsonb_build_object('format', 'mre.agents/1', 'rows', jsonb_build_array(jsonb_build_object('licensee_id', a2, 'agency_id', of2, 'phone', '021 999 9020', 'page', 'https://a.example.com', 'read_on', td))))->'skipped'->0->>'why' = 'no longer on the register');

  end if;
  -- 16. what the second review found, each with its rule
  create function pg_temp.law(nm text, em text default '', ph text default '', ar text[] default '{}') returns uuid language sql as $q$ insert into public.lawyers (name, email, phone, areas, source, first_seen, last_seen) values ($1, $2, $3, $4, 'nzls', current_date - 1, current_date - 1) returning id $q$;
  create function pg_temp.lic(nm text, o uuid) returns uuid language sql as $q$ insert into public.licensees (name, agency_id, source, first_seen, last_seen) values ($1, $2, 'rea', current_date - 1, current_date - 1) returning id $q$;
  create function pg_temp.mk(k text, id uuid, p jsonb) returns uuid language sql as $q$ select (public.agent_professional_make($1, $2, $3)->>'contact_id')::uuid $q$;
  create function pg_temp.per(nm text, em text, mob text, st text default 'active') returns uuid language plpgsql as $q$ declare v uuid; begin insert into public.crm_contacts (kind, display_name, status) values ('person', nm, st) returning id into v;
    if em <> '' then insert into public.crm_contact_methods (contact_id, kind, value) values (v, 'email', em); end if; if mob <> '' then insert into public.crm_contact_methods (contact_id, kind, value) values (v, 'mobile', mob); end if; return v; end $q$;
  if part in (0, 3) then
  -- somebody who said no is still somebody to ask about
  p1 := pg_temp.per('Rbtwo Eleanor Smith', 'nel.rbtwo@example.com', '021 999 8000', 'do_not_contact'); l1 := pg_temp.law('Rbtwo Nell Smythe', 'nel.rbtwo@example.com', '021 999 8000');
  r := public.agent_professional_make('lawyer', l1, '{"starred":true}'); perform pg_temp.ck('a closed email still asks who they are', r->>'state' = 'ask' and r->'maybe'->0->>'id' = p1::text and r->'maybe'->0->>'why' = 'Same email');
  r := public.agent_professional_make('lawyer', l1, jsonb_build_object('starred', true, 'contact', p1)); perform pg_temp.ck('and as them, no way to reach them', (r->'row'->>'no_contact')::boolean and r->'row'->>'phone' = '' and r->'row'->>'email' = '' and (r->'row'->>'starred')::boolean);
  -- the closed list, over what they were given too
  t1 := pg_temp.mk('trade', null, '{"name":"Rbtwo Patricia","phone":"021 999 8001","email":"pat.rbtwo@example.com","trades":["Builders"]}'); r := pg_temp.row('p:' || t1); perform pg_temp.ck('open to start with', r->>'phone' = '021 999 8001' and r->>'email' = 'pat.rbtwo@example.com' and not (r->>'no_contact')::boolean);
  insert into public.outreach_stops (names, folds, contact_id, kind, asked_on, created_by) values ('{Rbtwo Patricia}', '{rbtwo patricia}', t1, 'asked', td, 'x') returning id into v; r := pg_temp.row('p:' || t1);
  perform pg_temp.ck('asked not to be contacted', r->>'phone' = '' and r->>'email' = '' and (r->>'no_contact')::boolean and public.professional_shut() @> array['0219998001', 'pat.rbtwo@example.com']);
  update public.outreach_stops set lifted_at = now() where id = v; perform pg_temp.ck('and lifted', pg_temp.row('p:' || t1)->>'phone' = '021 999 8001');
  foreach x in array array['do_not_contact', 'deceased', 'out'] loop
    v := pg_temp.per('Rbtwo Somebody ' || x, '', '021 999 8001', case x when 'out' then 'active' else x end); if x = 'out' then update public.crm_contact_methods set opted_out_at = now() where contact_id = v; end if;
    r := pg_temp.row('p:' || t1); perform pg_temp.ck('a trade''s given mobile, closed for somebody else: ' || x, r->>'phone' = '' and r->>'email' = 'pat.rbtwo@example.com' and not (r->>'no_contact')::boolean); delete from public.crm_contact_methods where contact_id = v; end loop;
  v := pg_temp.per('Rbtwo Landline', '', ''); insert into public.crm_contact_methods (contact_id, kind, value, opted_out_at) values (v, 'phone', '03 999 8002', now()); t2 := pg_temp.mk('trade', null, '{"name":"Rbtwo Quincy","phone":"03 999 8002","trades":["Builders"],"fresh":true}');
  perform pg_temp.ck('a landline shared with somebody who said no still shows', pg_temp.row('p:' || t2)->>'phone' = '03 999 8002');
  a1 := pg_temp.lic('Rbtwo Agent Ada', of1); v := pg_temp.per('Rbtwo Ade', 'ada.rbtwo@example.com', '021 999 8003', 'do_not_contact'); perform public.agent_details_set(a1, '{"phone":"021 999 8003","email":"ada.rbtwo@example.com"}');
  r := pg_temp.row('a:' || a1); perform pg_temp.ck('an agent''s, typed and closed', r->>'phone' = '' and r->>'email' = '');
  perform public.agent_details_set(a1, '{"phone":null,"email":null}'); insert into public.licensee_details as z (licensee_id, agency_id, phone, email, page_url, read_on) values (a1, of1, '021 999 8003', 'ada.rbtwo@example.com', 'https://a.example.com', td) on conflict (licensee_id) do update set agency_id = excluded.agency_id, phone = excluded.phone, email = excluded.email, read_on = excluded.read_on;
  r := pg_temp.row('a:' || a1); perform pg_temp.ck('and from the website', r->>'phone' = '' and r->>'email' = '');
  -- marked do not contact, then archived: the mark is written over, Outreach's stop holds
  l1 := pg_temp.law('Rbtwo Una', 'una.rbtwo@example.com', '021 999 8004'); v := pg_temp.per('Rbtwo Una Other', 'una.rbtwo@example.com', '021 999 8004', 'do_not_contact'); perform public.outreach_status_run(array[v]); perform public.agent_person_archive(v);
  perform public.outreach_status_run(array[v]); r := pg_temp.row('l:' || l1); perform pg_temp.ck('archived with the mark written over: still closed', (select status = 'archived' from public.crm_contacts where id = v) and r->>'phone' = '' and r->>'email' = '');

  -- Undo takes back its own change and nothing since
  t1 := pg_temp.mk('trade', null, '{"name":"Rbtwo Undo","business":"Rbtwo Old Ltd","trades":["Builders"]}'); b := public.agent_professional_save(t1, '{"starred":true}')->'before';
  r2 := public.agent_professional_save(t1, '{"why":"Best roofer","trades":["Builders","Roofers"]}')->'before'; perform public.agent_professional_save(t1, '{"business":"Rbtwo New Ltd"}');
  r := public.agent_professional_save(t1, jsonb_build_object('undo', b)); perform pg_temp.ck('only the star', not (r->'row'->>'starred')::boolean and r->'row'->>'why' = 'Best roofer' and r->'row'->'trades' = '["Builders", "Roofers"]' and r->'row'->>'business' = 'Rbtwo New Ltd');
  r := public.agent_professional_save(t1, jsonb_build_object('undo', r->'before')); perform pg_temp.ck('and the undo undone', (r->'row'->>'starred')::boolean and r->'row'->>'why' = 'Best roofer');
  perform public.agent_professional_save(t1, '{"why":"Slow"}'); perform pg_temp.ck('changed again since: refused, and nothing changes', pg_temp.no(format('select public.agent_professional_save(%L, %L)', t1, jsonb_build_object('undo', r2))) like 'That can''t be undone now%' and pg_temp.row('p:' || t1)->>'why' = 'Slow' and pg_temp.row('p:' || t1)->'trades' = '["Builders", "Roofers"]');
  b := public.agent_professional_save(t1, '{"off":true}')->'before'; perform pg_temp.ck('off, and the star''s old undo doesn''t bring them back', pg_temp.no(format('select public.agent_professional_save(%L, %L)', t1, jsonb_build_object('undo', r->'before'))) like 'That can''t be undone now%');
  perform pg_temp.mk('trade', null, jsonb_build_object('contact', t1, 'trades', '["Painters"]'::jsonb)); perform pg_temp.ck('added again since: the old off isn''t undone over it', pg_temp.no(format('select public.agent_professional_save(%L, %L)', t1, jsonb_build_object('undo', b))) like 'That can''t be undone now%');
  perform pg_temp.ck('another''s undo', pg_temp.no(format('select public.agent_professional_save(%L, %L)', t2, jsonb_build_object('undo', b))) = 'That can''t be undone');

  -- blanks in an Add say nothing of somebody here already, and it can be undone
  t2 := pg_temp.mk('trade', null, '{"name":"Rbtwo Gale","trades":["Builders"],"why":"On time","starred":true}');
  r := public.agent_professional_make('trade', null, jsonb_build_object('name', 'Rbtwo Gale', 'trades', '["Painters"]'::jsonb, 'why', '', 'starred', false, 'contact', t2)); perform pg_temp.ck('his line and star stay', r->'row'->>'why' = 'On time' and (r->'row'->>'starred')::boolean and r->'row'->'trades' = '["Builders", "Painters"]');
  r := public.agent_professional_save(t2, jsonb_build_object('undo', r->'before')); perform pg_temp.ck('and that Add undone', r->'row'->'trades' = '["Builders"]' and (r->'row'->>'starred')::boolean);

  -- a new register entry for somebody who left: what he typed, took off and turned down goes across; and "yes, them" taken back
  l1 := pg_temp.law('Rbtwo Dana Lee', 'dana.rbtwo@example.com', '', '{Property,Criminal}'); p1 := pg_temp.mk('lawyer', l1, '{"starred":true,"why":"Calm"}');
  perform public.agent_directory_correct('lawyer', l1, 'phone', '"021 999 8005"'); perform public.agent_directory_correct('lawyer', l1, 'areas', '["Property","Trusts"]'); perform public.agent_directory_correct('lawyer', l1, 'address', '"1 Rbtwo Lane"');
  insert into public.lawyer_area_ideas (lawyer_id, area, page_url, read_on, filed_by, answer, answered_at, added) values (l1, 'Tax', 'https://a.example.com', td, 'x', false, now(), false), (l1, 'Mining', 'https://a.example.com', td, 'x', true, now(), true);
  update public.lawyers set gone_at = now() where id = l1; l2 := pg_temp.law('Rbtwo Dana Lee', 'dana2.rbtwo@example.com', '021 999 8006', '{Property,Criminal,Mining,Family}');
  insert into public.lawyer_area_ideas (lawyer_id, area, page_url, read_on, filed_by) values (l2, 'Tax', 'https://a.example.com', td, 'x'); perform public.agent_directory_correct('lawyer', l2, 'address', '"2 Rbtwo Lane"');
  r := public.agent_professional_make('lawyer', l2, jsonb_build_object('contact', p1)); r2 := r->'row'; b := r->'before';
  perform pg_temp.ck('his number, not the one he took off, and no idea again', r2->>'phone' = '021 999 8005' and r2->'areas' = '["Family", "Mining", "Property", "Trusts"]' and r2->'ideas' = '[]' and r2->>'address' = '2 Rbtwo Lane' and r2->>'why' = 'Calm' and (r2->>'starred')::boolean);
  perform public.agent_area_idea((select id from public.lawyer_area_ideas where lawyer_id = l2 and area = 'Mining'), null); perform pg_temp.ck('undoing the old tick leaves what the register lists now', pg_temp.row('l:' || l2)->'areas' = '["Family", "Mining", "Property", "Trusts"]');
  r := public.agent_professional_save(p1, jsonb_build_object('undo', b)); r2 := pg_temp.row('l:' || l2);
  perform pg_temp.ck('"yes, them" taken back: the star, the line and the old entry', r->'row'->>'lawyer_id' = l1::text and (r->'row'->>'starred')::boolean and r->'row'->>'why' = 'Calm' and r->'row'->'areas' = '["Property", "Trusts"]' and r->'row'->>'phone' = '021 999 8005');
  perform pg_temp.ck('and the new entry as it was', r2->'contact_id' = 'null'::jsonb and r2->>'phone' = '021 999 8006' and r2->'areas' @> '["Criminal", "Family", "Mining", "Property"]' and jsonb_array_length(r2->'areas') = 4 and jsonb_array_length(r2->'ideas') = 1 and r2->>'address' = '2 Rbtwo Lane' and (select count(*) from public.lawyer_area_ideas where lawyer_id = l1) = 2
     and (select string_agg(value_norm, ',' order by value_norm) = 'dana.rbtwo@example.com' from public.crm_contact_methods where contact_id = p1));
  -- agents: each of phone and email by itself, and back
  end if; if part in (0, 4) then
  a1 := pg_temp.lic('Rbtwo Nat', of1); p2 := pg_temp.mk('agent', a1, '{}'); perform public.agent_details_set(a1, '{"email":"nat.rbtwo@example.com","phone":"021 999 8007"}'); update public.licensees set gone_at = now() where id = a1;
  a2 := pg_temp.lic('Rbtwo Nat', of1); perform public.agent_details_set(a2, '{"phone":"021 999 8008"}'); r := public.agent_professional_make('agent', a2, jsonb_build_object('contact', p2));
  perform pg_temp.ck('typed on either', r->'row'->>'phone' = '021 999 8008' and r->'row'->>'email' = 'nat.rbtwo@example.com');
  perform public.agent_professional_save(p2, jsonb_build_object('undo', r->'before')); perform pg_temp.ck('and back', pg_temp.row('a:' || a2)->>'email' = '' and pg_temp.row('a:' || a2)->>'phone' = '021 999 8008' and pg_temp.row('a:' || a1)->>'email' = 'nat.rbtwo@example.com');

  -- joins: what he typed goes with whichever entry gives way, in both directions
  foreach x in array array['kept', 'goes'] loop
    l1 := pg_temp.law('Rbtwo Join ' || x); p1 := pg_temp.mk('lawyer', l1, '{"fresh":true,"starred":true}'); perform public.agent_directory_correct('lawyer', l1, 'phone', '"021 999 8009"'); update public.lawyers set gone_at = now() where id = l1;
    l2 := pg_temp.law('Rbtwo Join ' || x); p2 := pg_temp.mk('lawyer', l2, '{"fresh":true}'); perform public.person_join_carry(case x when 'kept' then p2 else p1 end, case x when 'kept' then p1 else p2 end); r := pg_temp.row('l:' || l2);
    perform pg_temp.ck('a join, the one that left ' || x, r->>'phone' = '021 999 8009' and (r->>'starred')::boolean and r->'moved' = 'null'::jsonb and r->>'contact_id' = (case x when 'kept' then p1 else p2 end)::text); end loop;
  a1 := pg_temp.lic('Rbtwo Join Agent', of1); p1 := pg_temp.mk('agent', a1, '{"fresh":true}'); perform public.agent_details_set(a1, '{"phone":"021 999 8010"}'); update public.licensees set gone_at = now() where id = a1;
  a2 := pg_temp.lic('Rbtwo Join Agent', of1); p2 := pg_temp.mk('agent', a2, '{"fresh":true}'); perform public.person_join_carry(p1, p2); perform pg_temp.ck('an agent''s typed number too', pg_temp.row('a:' || a2)->>'phone' = '021 999 8010');
  -- the star, said before it goes, both ways round and through the page's own reader
  l1 := pg_temp.law('Rbtwo Fay'); p1 := pg_temp.mk('lawyer', l1, '{"starred":true}'); a1 := pg_temp.lic('Rbtwo Fay', of1); p2 := pg_temp.mk('agent', a1, '{"fresh":true}'); update public.lawyers set gone_at = now() where id = l1; update public.licensees set gone_at = now() where id = a1;
  perform pg_temp.ck('both have left: the kept one decides', public.professional_join_says(p1, p2) like '%the star goes.' and public.professional_join_says(p2, p1) = '' and public.double_plan('person', p2, p1)::text like '%so the star goes.%' and public.double_plan('person', p1, p2)::text not like '%so the star goes.%');
  perform public.person_join_carry(p1, p2); perform pg_temp.ck('and so it is', (select licensee_id = a1 and starred_at is null from public.professionals where contact_id = p2));
  -- apart after a join: an email she had from somewhere else stays, one he was given stays, and a copy opted out of stays as the record of it
  l1 := pg_temp.law('Rbtwo Xen', 'xen.rbtwo@example.com', '021 999 8011'); p1 := pg_temp.mk('lawyer', l1, '{"starred":true}'); insert into public.crm_contacts (kind, display_name) values ('person', 'Rbtwo Xen K') returning id into p2;
  insert into public.crm_contact_methods (contact_id, kind, value, got, found_where) values (p2, 'mobile', '021 999 8011', 'found', 'Her own website'); perform public.person_join_carry(p1, p2);
  perform public.agent_professional_save(p2, '{"apart":true}'); perform pg_temp.ck('her own found number stays', (select count(*) = 1 from public.crm_contact_methods where contact_id = p2 and kind = 'mobile'));
  l1 := pg_temp.law('Rbtwo Yan', 'yan.rbtwo@example.com', '021 999 8012'); p1 := pg_temp.mk('lawyer', l1, '{"starred":true}'); perform public.agent_contact_method(p1, '{"kind":"email","value":"yan.home.rbtwo@example.com","got":"found","found_where":"A card"}'); update public.crm_contact_methods set got = 'given' where contact_id = p1 and kind = 'mobile';
  b := public.agent_professional_save(p1, '{"apart":true}')->'before'; perform pg_temp.ck('apart takes only the copies', (select string_agg(value_norm, ',' order by value_norm) = '0219998012,yan.home.rbtwo@example.com' from public.crm_contact_methods where contact_id = p1));
  update public.lawyers set gone_at = now() where id = l1; r := public.agent_professional_save(p1, jsonb_build_object('undo', b)); perform pg_temp.ck('undone, though they have left the register since', r->'row'->>'lawyer_id' = l1::text and (r->'row'->>'starred')::boolean);
  l1 := pg_temp.law('Rbtwo Zed', 'zed.rbtwo@example.com'); p1 := pg_temp.mk('lawyer', l1, '{"starred":true}'); update public.crm_contact_methods set opted_out_at = now() where contact_id = p1; b := public.agent_professional_save(p1, '{"apart":true}')->'before';
  perform pg_temp.ck('an opt-out is never taken off', (select count(*) = 1 from public.crm_contact_methods where contact_id = p1)); p2 := pg_temp.mk('lawyer', l1, '{"fresh":true,"why":"Other"}');
  perform pg_temp.ck('given to somebody else since: refused, and theirs is as it was', pg_temp.no(format('select public.agent_professional_save(%L, %L)', p1, jsonb_build_object('undo', b))) <> '' and (select why = 'Other' from public.professionals where contact_id = p2));
  -- somebody whose own entry is on the register now is never taken over
  l2 := pg_temp.law('Rbtwo Zed Two'); perform pg_temp.ck('nobody still on the register is taken over', pg_temp.no(format('select public.agent_professional_make(''lawyer'', %L, ''{"contact":"%s"}'')', l2, p2)) like '%already here as a lawyer on the register');

  -- and what breaking each rule on purpose showed wasn't checked
  t2 := pg_temp.mk('trade', null, '{"name":"Rbtwo Lee Line","phone":"03 999 8020","trades":["Builders"]}'); update public.crm_contact_methods set opted_out_at = now() where contact_id = t2; perform pg_temp.ck('their own landline, opted out', pg_temp.row('p:' || t2)->>'phone' = '');
  l1 := pg_temp.law('Rbtwo Moss', 'moss.rbtwo@example.com'); update public.lawyers set firm_id = f1 where id = l1; p1 := pg_temp.mk('lawyer', l1, '{"starred":true}'); update public.lawyers set gone_at = now() where id = l1;
  l2 := pg_temp.law('Rbtwo Moss', 'moss2.rbtwo@example.com'); update public.lawyers set firm_id = f2 where id = l2; p2 := pg_temp.mk('lawyer', l2, '{"fresh":true}');
  v := pg_temp.per('Rbtwo Joined', 'joined.rbtwo@example.com', ''); update public.crm_contacts set archived_at = now(), status = 'archived' where id = v; perform pg_temp.ck('one joined away is never offered', public.professional_maybe('trade', 'Rbtwo Joined', '', 'joined.rbtwo@example.com', '') = '[]');
  update public.lawyers set firm_id = f1 where id = l2; perform public.person_join_carry(p1, p2); perform pg_temp.ck('a star that comes across says nothing of a move he hasn''t missed', (pg_temp.row('l:' || l2)->>'starred')::boolean and pg_temp.row('l:' || l2)->'moved' = 'null'::jsonb);
  insert into public.crm_contact_methods (contact_id, kind, value, got, found_where) values (p2, 'email', 'moss.rbtwo@example.com', 'found', 'Law Society register'); perform public.agent_professional_save(p2, '{"apart":true}'); perform pg_temp.ck('apart after a join takes both entries'' copies', not exists (select 1 from public.crm_contact_methods where contact_id = p2));
  a1 := pg_temp.lic('Rbtwo Olga', of1); perform public.agent_details_set(a1, '{"phone":"021 999 8021"}'); p1 := pg_temp.mk('agent', a1, '{}'); perform pg_temp.ck('an agent''s number while here', pg_temp.row('a:' || a1)->>'phone' = '021 999 8021'); perform public.agent_person_archive(p1); r := pg_temp.row('a:' || a1);
  perform pg_temp.ck('archived: not on the row, nor in what a search finds', r->>'phone' = '' and r->>'archived' = p1::text and r->>'find' not like '%8021%');
  l1 := pg_temp.law('Rbtwo Peg', 'peg.rbtwo@example.com'); p1 := pg_temp.mk('lawyer', l1, '{}'); perform public.agent_person_archive(p1); perform pg_temp.ck('a lawyer the same', pg_temp.row('l:' || l1)->>'find' not like '%peg.rbtwo@%');
  l1 := pg_temp.law('Rbtwo Rae'); p1 := pg_temp.mk('lawyer', l1, '{"starred":true,"why":"Quick"}'); update public.lawyers set gone_at = now() where id = l1; a1 := pg_temp.lic('Rbtwo Rae', of1); r := public.agent_professional_make('agent', a1, jsonb_build_object('contact', p1));
  perform pg_temp.ck('a lawyer who left is an agent now: no star', r->>'state' = 'there' and not (r->'row'->>'starred')::boolean and r->'row'->>'why' = 'Quick'); r := public.agent_professional_save(p1, jsonb_build_object('undo', r->'before')); perform pg_temp.ck('and that taken back, star and all', (r->'row'->>'starred')::boolean and r->'row'->>'lawyer_id' = l1::text and pg_temp.row('a:' || a1)->'contact_id' = 'null'::jsonb);

  -- sites: a no stays a no until he says why, and two are settled
  perform pg_temp.ck('never these two', pg_temp.no('select public.agent_professional_site(''rea.govt.nz'', true, current_date - 1, ''x'')') like 'Not from%' and pg_temp.no('select public.agent_professional_site(''www.trademe.co.nz'', true, current_date - 1, ''x'')') like 'Not from%' and not public.professional_page_ok('https://portal.rea.govt.nz/x'));
  perform pg_temp.ck('a no made a yes needs its reason', pg_temp.no('select public.agent_professional_site(''ljhooker.co.nz'', true, current_date - 1, '''')') like 'It says no now%' and pg_temp.no('select public.agent_professional_site(''gen.nz'', true, current_date - 1, '''')') like 'That isn''t a website');
  -- a trade renamed: not onto a chip nobody has yet
  perform public.agent_tap_extra('trades', 'Rbtwo Fencers', true); perform pg_temp.ck('nor onto a chip with nobody in it', pg_temp.no('select public.agent_trade_rename(''Roofers'', ''rbtwo fencers'')') like 'You already have%');


  -- 15. exactly one kind
  perform pg_temp.ck('never two kinds, never none', pg_temp.no(format('insert into public.professionals (contact_id) values (%L)', p1)) like '%professionals_one_kind%' and pg_temp.no(format('update public.professionals set trades = ''{a}'' where contact_id = %L', p1)) like '%professionals_one_kind%');

  end if; if part in (0, 5, 6) then
  create function pg_temp.se(q text) returns jsonb language sql as $q$ select public.agent_search($1, '{}'::jsonb) $q$;
  create function pg_temp.lines(j jsonb, c uuid) returns text language sql as $q$ select string_agg(e->>'k' || '/' || (e->>'a') || '=' || (e->>'t'), ' | ' order by e->>'k', e->>'a') from jsonb_array_elements(j->'found') f, jsonb_array_elements(f->'lines') e where f->>'id' = c::text $q$;
  end if; if part in (0, 5) then
  -- 16. one search bar (114): a professional is one result, and Undo of 115 puts its two functions back to the letter
  perform pg_temp.ck('search: only the pieces changed', public.professional_search_text('public.search_rows()', false) || public.professional_search_text('public.agent_search(text,jsonb)', false) = sr
    and pg_temp.no('select public.professional_search_text(''public.agent_search(text,jsonb)'', true)') like 'STOPPED: 115 can''t find its place%');
  r := public.agent_directory_refresh(jsonb_build_object('format', 'mre.directory/1', 'list', 'lawyers', 'source', 'nzls', 'full', false, 'gathered_on', td, 'rows', jsonb_build_array(jsonb_build_object('name', 'Ora Qzbarrow', 'firm', 'Qzfirmly Law', 'areas', jsonb_build_array('Qzwills', 'Family'), 'email', 'ora.rbse@example.com', 'phone', '03 999 7001', 'firm_phone', '03 999 7000'))));
  select id into l1 from public.lawyers where name = 'Ora Qzbarrow'; r := pg_temp.se('qzbarrow');
  perform pg_temp.ck('search: on the register only, a register row', r->'people'->>'n' = '1' and r->'people'->'rows'->0->>'id' = l1::text and r->'total'->>'p' = '0');
  p1 := pg_temp.mk('lawyer', l1, '{"starred":true,"why":"Qzprompt every time"}'); r := pg_temp.se('qzbarrow');
  perform pg_temp.ck('search: with a profile, that person and nobody else', r->'people'->>'n' = '0' and r->'total'->>'p' = '1' and r->'found'->0->>'id' = p1::text and r->'found'->0->>'sub' = 'Lawyer, Qzfirmly Law' and r->'found'->0->>'to' = 'people/' || p1);
  perform pg_temp.ck('search: by their firm', pg_temp.se('qzfirmly')->'total'->>'p' = '1' and pg_temp.se('qzfirmly')->'people'->>'n' = '0');
  perform pg_temp.ck('search: by a speciality', pg_temp.lines(pg_temp.se('qzwills'), p1) = 'pro/lawyer=Qzwills, Family' or pg_temp.lines(pg_temp.se('qzwills'), p1) = 'pro/lawyer=Family, Qzwills');
  perform pg_temp.ck('search: by why', pg_temp.lines(pg_temp.se('qzprompt'), p1) = 'pro/why=Qzprompt every time');
  perform pg_temp.ck('search: by the register''s landline, once', pg_temp.lines(pg_temp.se('039997001'), p1) = 'pro/phone=03 999 7001' and pg_temp.se('039997001')->'people'->>'n' = '0');
  perform pg_temp.ck('search: an email on their profile already is said once', (select count(*) = 1 from public.professional_lines() y where y.cid = p1 and y.a = 'phone') and not exists (select 1 from public.professional_lines() y where y.cid = p1 and y.a = 'email'));
  perform pg_temp.ck('search: only this person', public.agent_search('qzprompt', jsonb_build_object('person', p1))->'total'->>'p' = '1');
  update public.crm_contacts set status = 'do_not_contact' where id = p1; perform pg_temp.ck('search: the register''s number of somebody not to be contacted isn''t shown', pg_temp.lines(pg_temp.se('039997001'), p1) is null and pg_temp.lines(pg_temp.se('qzprompt'), p1) is not null); update public.crm_contacts set status = 'active' where id = p1;
  perform public.agent_person_archive(p1); r := pg_temp.se('qzbarrow'); perform pg_temp.ck('search: archived, they are a register row again', r->'people'->>'n' = '1' and r->'total'->>'p' = '0' and pg_temp.se('qzprompt')->'total'->>'p' = '0');
  t1 := pg_temp.mk('trade', null, '{"name":"Pim Qzhammer","business":"Qzshed Builds","phone":"021 999 7003","trades":["Qzdeckers","Builders"],"why":"Tidy"}'); r := pg_temp.se('qzdeckers');
  perform pg_temp.ck('search: a trade, by what they do', r->'total'->>'p' = '1' and r->'found'->0->>'id' = t1::text and r->'found'->0->>'sub' = 'Qzshed Builds · Builders, Qzdeckers' and pg_temp.se('qzshed')->'total'->>'p' = '1' and pg_temp.lines(pg_temp.se('0219997003'), t1) = 'reach/mobile=021 999 7003');
  a1 := pg_temp.lic('Kit Qzlister', of1); perform pg_temp.ck('search: an agent with no number', pg_temp.se('qzlister')->'people'->>'n' = '1'); perform public.agent_details_set(a1, '{"phone":"021 999 7005"}');
  perform pg_temp.ck('search: an agent by the number he typed', pg_temp.se('0219997005')->'people'->'rows'->0->>'id' = a1::text);
  a2 := pg_temp.lic('Lou Qzlister', of1); insert into public.licensee_details (licensee_id, agency_id, phone, page_url, read_on) values (a2, of1, '021 999 7006', 'https://rbse.example.com/lou', td); perform pg_temp.ck('search: and by the one read for them', pg_temp.se('0219997006')->'people'->>'n' = '1');
  update public.licensees set agency_id = of2 where id = a2; perform pg_temp.ck('search: not by one from an agency they have left', pg_temp.se('0219997006')->'people'->>'n' = '0');
  p2 := pg_temp.mk('agent', a1, '{}'); r := pg_temp.se('qzlister'); perform pg_temp.ck('search: an agent with a page', r->'total'->>'p' = '1' and r->'found'->0->>'sub' like 'Agent, %' and r->'people'->>'n' = '1' and pg_temp.se('0219997005')->'people'->>'n' = '0' and pg_temp.se('0219997005')->'total'->>'p' = '1');
  end if; if part in (0, 6) then
  if part = 6 then   -- what the piece before left behind that these need
    a1 := pg_temp.lic('Kit Qzlister', of1); perform public.agent_details_set(a1, '{"phone":"021 999 7005"}'); p2 := pg_temp.mk('agent', a1, '{}');
  end if;
  -- (review) by the register's own name for them, by their office, and never a closed number
  perform public.agent_directory_refresh(jsonb_build_object('format', 'mre.directory/1', 'list', 'lawyers', 'source', 'nzls', 'full', false, 'gathered_on', td, 'rows', jsonb_build_array(jsonb_build_object('name', 'Robert Qzshort', 'firm', 'Qzfirmly Law', 'email', 'bob.rbse@example.com', 'phone', '021 999 7011'))));
  select id into l2 from public.lawyers where name = 'Robert Qzshort'; insert into public.crm_contacts (kind, display_name) values ('person', 'Bob Qzshort') returning id into p3; perform public.agent_professional_make('lawyer', l2, jsonb_build_object('contact', p3));
  r := pg_temp.se('robert qzshort'); perform pg_temp.ck('search: by the name the register has', r->'total'->>'p' = '1' and r->'found'->0->>'id' = p3::text and pg_temp.lines(r, p3) = 'pro/name=Robert Qzshort' and r->'people'->>'n' = '0');
  delete from public.crm_contact_methods where contact_id = p3; perform pg_temp.ck('search: their open number', pg_temp.lines(pg_temp.se('0219997011'), p3) = 'pro/phone=021 999 7011');
  insert into public.crm_contacts (kind, display_name) values ('person', 'Qzother Record') returning id into t2; insert into public.crm_contact_methods (contact_id, kind, value, opted_out_at) values (t2, 'mobile', '021 999 7011', now()), (t2, 'email', 'bob.rbse@example.com', now());
  perform pg_temp.ck('search: closed on another record: not shown', pg_temp.lines(pg_temp.se('0219997011'), p3) is null and pg_temp.lines(pg_temp.se('bob.rbse'), p3) is null);
  update public.agencies set office = 'Qzbayside' where id = of1; r := pg_temp.se('qzbayside'); perform pg_temp.ck('search: an agent with a page, by their office', pg_temp.lines(r, p2) = 'pro/office=Qzbayside');
  -- (second review) an agent with no page: a number closed on somebody else's record doesn't find them either
  a2 := pg_temp.lic('Mo Qzlister', of1); perform public.agent_details_set(a2, '{"phone":"021 999 7012"}'); perform pg_temp.ck('search: an agent with no page, by an open number', pg_temp.se('0219997012')->'people'->>'n' = '1');
  insert into public.crm_contact_methods (contact_id, kind, value, opted_out_at) values (t2, 'mobile', '021 999 7012', now()); perform pg_temp.ck('search: and not by a closed one', pg_temp.se('0219997012')->'people'->>'n' = '0' and pg_temp.se('mo qzlister')->'people'->>'n' = '1');
  -- (third review) the closed numbers are worked out once or twice for a search, never once for each agent. Counted only where this role may count
  begin perform set_config('track_functions', 'all', true); exception when insufficient_privilege then null; end;
  if current_setting('track_functions') = 'all' then
    for i in 1..8 loop perform pg_temp.lic('Qzmany ' || i, of1); end loop; discard plans; n := coalesce((select calls from pg_stat_xact_user_functions where funcname = 'professional_shut'), 0); perform pg_temp.se('qzmany');
    perform pg_temp.ck('search: closed numbers worked out once', coalesce((select calls from pg_stat_xact_user_functions where funcname = 'professional_shut'), 0) - n between 1 and 2); perform set_config('track_functions', 'none', true);
  end if;
  -- a number that asked the texts to stop
  perform pg_temp.ck('no stop: Text is offered', pg_temp.row('a:' || a1)->>'no_text' = 'false'); perform public.text_stop_number(public.report_text_e164('021 999 7005'), 'reply', 'STOP');
  perform pg_temp.ck('a stop: it isn''t, on the list or their page', pg_temp.row('a:' || a1)->>'no_text' = 'true' and public.agent_professional(p2)->>'no_text' = 'true');
  perform pg_temp.ck('search: nobody else is a professional', public.professional_brief(gen_random_uuid()) is null);

  end if;
  select count(*), array_agg(k order by k) filter (where not ok) into n, bad from prres;
  raise exception 'ROLLBACK % of % failed%', coalesce(cardinality(bad), 0), n, coalesce(': ' || array_to_string(bad, ' | '), '');
end $t$;
