-- Rollback test for migration 141 (new listings, and the doors round them). tests/listings-rollback.js puts the whole migration inside the block, so one statement applies it, runs
-- the checks and then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented homes, people and agencies only; no email is read and none is sent.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; j2 jsonb; r record; agent text; other text; claude text := '{"email":"Claude","role":"service_role"}'; t0 timestamptz := now() - interval '2 hours'; td date := (now() at time zone 'Pacific/Auckland')::date;
  b_funcs text; b_trg text; b_pol text; b_tab text; b_homes text; b_stops text; b_people text; n0 int; h1 uuid; h2 uuid; h3 uuid; f1 uuid; f2 uuid; a1 uuid; a2 uuid; x uuid; w uuid; c uuid; st uuid; run uuid; cn uuid; pr text := encode(sha256('rb-listings-pass'::bytea), 'hex');
  chg text[] := array['for_sale_json', 'agent_for_sale_list', 'agent_for_sale_near', 'agent_for_sale_offer', 'agent_for_sale_request', 'claude_add', 'claude_do', 'claude_undo_do', 'agent_claude_undo']; nm text; outs text; d text[]; i int;
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  other := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e7', 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (chg);
  select string_agg(p.proname || coalesce(p.proacl::text, ''), ',' order by p.proname) into b_people from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (chg);
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into b_trg from pg_trigger where not tgisinternal; select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) into b_pol from pg_policies q where schemaname = 'public';
  select md5(string_agg(q.table_name || q.column_name || q.data_type, ',' order by q.table_name, q.ordinal_position)) into b_tab from information_schema.columns q where q.table_schema = 'public';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_homes from public.for_sale_homes q; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_stops from public.outreach_stops q; select count(*) into n0 from public.for_sale_homes;

__MIGRATION__

  -- ── what it leaves alone ──
  CHECK('no other function changed', b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (chg)
    and p.proname !~ '^(listing_|door_|agent_listing|agent_door_|claude_listings$)'));
  CHECK('the nine it changed may be called by whoever could before', b_people = (select string_agg(p.proname || coalesce(p.proacl::text, ''), ',' order by p.proname) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (chg)));
  CHECK('no trigger changed', b_trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal and tgrelid not in ('public.listing_sightings'::regclass, 'public.door_knocks'::regclass)));
  CHECK('no policy changed', b_pol = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) from pg_policies q where schemaname = 'public' and tablename !~ '^(listing_|door_)'));
  CHECK('no column of another table changed', b_tab = (select md5(string_agg(q.table_name || q.column_name || q.data_type, ',' order by q.table_name, q.ordinal_position)) from information_schema.columns q where q.table_schema = 'public' and q.table_name !~ '^(listing_|door_)'));
  CHECK('his For-sale list as it was', b_homes = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.for_sale_homes q) and b_stops = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.outreach_stops q));
  CHECK('his six suburbs', (select suburbs = array['Maori Hill', 'Glenleith', 'Dalmore', 'Pine Hill', 'Liberton', 'Saint Clair'] from public.listing_settings));
  CHECK('Tim''s own functions: signed in only', (select bool_and(not has_function_privilege('anon', p.oid, 'execute') and has_function_privilege('authenticated', p.oid, 'execute') and p.prosecdef and p.proconfig = array['search_path=public'] and p.prosrc ~ 'if not public\.is_agent\(\) then raise') and count(*) = 14 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^(agent_listing|agent_door_)'));
  CHECK('the inside ones: nobody', (select bool_and(not has_function_privilege('anon', p.oid, 'execute') and not has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('service_role', p.oid, 'execute')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^(listing_|door_|claude_listings$)'));
  CHECK('the tables: read only, by him', (select bool_and(c.relrowsecurity and has_table_privilege('authenticated', c.oid, 'select') and not has_table_privilege('authenticated', c.oid, 'insert') and not has_table_privilege('authenticated', c.oid, 'update') and not has_table_privilege('authenticated', c.oid, 'delete') and not has_table_privilege('anon', c.oid, 'select') and not has_table_privilege('service_role', c.oid, 'select')) and count(*) = 5
    from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname ~ '^(listing_|door_)'));
  perform set_config('request.jwt.claims', other, true);
  foreach nm in array array['agent_listings_home()', 'agent_listings()', 'agent_listings_looked()', 'agent_listing_suburbs(null)', 'agent_listing(null)', 'agent_listing_same(null, null)', 'agent_door_marks(null, null)', 'agent_listing_add(null)', 'agent_listing_answer(null, null)', 'agent_door_run_start(null)', 'agent_door_run(null)', 'agent_door_tick(null)', 'agent_door_run_end(null)', 'agent_door_runs()'] loop
    REFUSED(nm || ' by somebody else', 'select public.' || nm, 'Agent only'); end loop;

  -- ── one email ──
  perform set_config('request.jwt.claims', claude, true);
  j := public.claude_add('add_listings', jsonb_build_object('site', 'realestate', 'email_id', 'rb-mail-1', 'received_at', to_char(t0 at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), 'said', '5', 'homes', jsonb_build_array(
    '{"address":"40 Rbell Street","suburb":"Maori Hill","agency":"Rb Harbour Realty","method":"Deadline sale","price":"Deadline sale","type":"House","beds":3,"baths":1,"link":"https://www.realestate.co.nz/4200001/residential/sale/40-rbell-street?utm=secret#x"}'::jsonb,
    '{"address":"7 Rbayle Road, St Clair, Dunedin","suburb":"St Clair","method":"Asking price","price":"Asking price $650,000","type":"Unit","beds":"2"}'::jsonb,
    '{"address":"9 Rbcroft Street","suburb":"Rbvale","price":"Enquiries over $500,000"}'::jsonb)));
  a1 := (select id from public.listing_alerts where email_id = 'rb-mail-1'); f1 := (j->>'id')::uuid;
  CHECK('three new, two missing', j @> '{"new":3,"known":0,"missing":2,"kind":"listings"}' and f1 is not null);
  select id into h1 from public.for_sale_homes where address = '40 Rbell Street'; select id into h2 from public.for_sale_homes where address = '7 Rbayle Road'; select id into h3 from public.for_sale_homes where address = '9 Rbcroft Street';
  CHECK('the first, its facts', (select source = 'alert' and status = 'for_sale' and suburb = 'Maori Hill' and method = 'Deadline sale' and price is null and bedrooms = 3 and bathrooms = 1 and agency = 'Rb Harbour Realty' and listed_on = (t0 at time zone 'Pacific/Auckland')::date and ad_text = '' and photos = '[]' and source_url = 'https://www.realestate.co.nz/4200001/residential/sale/40-rbell-street' from public.for_sale_homes where id = h1));
  CHECK('the second: its suburb as the portal spells it, and its price', (select suburb = 'Saint Clair' and price = 650000 and bedrooms = 2 from public.for_sale_homes where id = h2));
  CHECK('the third: words are not a price', (select price is null from public.for_sale_homes where id = h3) and (select price_words = 'Enquiries over $500,000' from public.listing_sightings where home_id = h3));
  CHECK('filed once, as Claude''s', (select count(*) = 1 and bool_and(words like '3 new homes from realestate.co.nz, %. 2 more weren''t in the email' and kind = 'listings' and state = 'in') from public.claude_filings where id = f1));
  j := public.claude_listings(jsonb_build_object('site', 'realestate', 'email_id', 'rb-mail-1', 'received_at', t0::text, 'homes', '[{"address":"11 Rbother Street","suburb":"Rbvale"}]'::jsonb));
  CHECK('the same email twice is filed once', j @> '{"already":true,"new":0,"known":3,"missing":2}' and not exists (select 1 from public.for_sale_homes where address = '11 Rbother Street'));

  -- ── the other site, and the same home twice ──
  j := public.claude_listings(jsonb_build_object('site', 'trademe', 'email_id', 'rb-mail-1', 'received_at', (t0 + interval '1 hour')::text, 'said', 2, 'homes', '[{"address":"40 Rbell St, Maori Hill, Dunedin City","suburb":"Maori Hill","beds":4,"link":"https://www.trademe.co.nz/a/property/residential/sale/otago/dunedin/maori-hill/listing/5200001"},{"address":"40 Rbell Street","suburb":"Maori Hill"}]'::jsonb)); f2 := (j->>'id')::uuid; a2 := (select id from public.listing_alerts where site = 'trademe' and email_id = 'rb-mail-1');
  CHECK('a home on both sites is one home', j @> '{"new":0,"known":1,"missing":0}' and (select count(*) = 1 from public.for_sale_homes where address ~ '^40 Rbell'));
  CHECK('and a later alert''s figure is taken', (select bedrooms = 4 and source_url like '%realestate%' from public.for_sale_homes where id = h1));
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_listing(h1);
  CHECK('the page says both sites', j->'sites' @> '[{"site":"realestate","link":"https://www.realestate.co.nz/4200001/residential/sale/40-rbell-street"},{"site":"trademe"}]' and jsonb_array_length(j->'sites') = 2 and j->>'price_words' = 'Deadline sale' and j->>'home_type' = 'House' and (j->>'mine')::boolean and (j->>'days')::int = td - (t0 at time zone 'Pacific/Auckland')::date);
  CHECK('nothing of the reader in a link', not exists (select 1 from public.listing_sightings where link ~ '[?#]'));
  update public.for_sale_homes set bedrooms = 5, field_sources = field_sources || '{"bedrooms":{"source":"tim","corrected":true}}' where id = h1;
  perform set_config('request.jwt.claims', claude, true);
  j := public.claude_listings(jsonb_build_object('site', 'realestate', 'email_id', 'rb-mail-2', 'received_at', (t0 + interval '90 minutes')::text, 'homes', '[{"address":"40A Rbell Street","suburb":"Maori Hill","beds":2},{"address":"40 Rbell Street","suburb":"Maori Hill","beds":3,"method":"Auction"}]'::jsonb));
  CHECK('his correction stays, and 40A is another home', j @> '{"new":1,"known":1}' and (select bedrooms = 5 and method = 'Auction' from public.for_sale_homes where id = h1));

  -- ── what is refused: that home only, told by its place in the list and why, and counted ──
  select count(*) into n0 from public.for_sale_homes;
  for r in select * from (values
      ('a photo', '{"address":"1 Rbno Street","suburb":"Rbvale","photo":"https://x"}', 'Only the address'), ('an agent''s name', '{"address":"1 Rbno Street","suburb":"Rbvale","agent":"Rb Person"}', 'Only the address'), ('advert words', '{"address":"1 Rbno Street","suburb":"Rbvale","text":"Sunny"}', 'Only the address'),
      ('no address', '{"suburb":"Rbvale"}', 'no address'), ('no suburb', '{"address":"1 Rbno Street"}', 'no suburb'), ('another site''s link', '{"address":"1 Rbno Street","suburb":"Rbvale","link":"https://www.trademe.co.nz/a/1"}', 'own page'), ('a look-alike link', '{"address":"1 Rbno Street","suburb":"Rbvale","link":"https://www.realestate.co.nz.example.com/1"}', 'own page'),
      ('an email address in a field', '{"address":"1 Rbno Street","suburb":"Rbvale","agency":"rb@example.com"}', 'link or an email'), ('beds in words', '{"address":"1 Rbno Street","suburb":"Rbvale","beds":"three"}', 'must be a number'), ('a home that isn''t one', '"1 Rbno Street"', 'not written as a home'),
      ('a phone number', '{"address":"1 Rbno Street","suburb":"Rbvale","agency":"Rb 021 555 0100"}', 'phone number'), ('a phone number with its country', '{"address":"1 Rbno Street","suburb":"Rbvale","method":"Ring +64 (21) 555-010"}', 'phone number'), ('a phone number for a price', '{"address":"1 Rbno Street","suburb":"Rbvale","price":"Call 03 555 0100"}', 'phone number'), ('a phone number for an address', '{"address":"021 555 0100 Rbno Street","suburb":"Rbvale"}', 'phone number'),
      ('a web address with no www', '{"address":"1 Rbno Street","suburb":"Rbvale","agency":"rbno-realty.co.nz"}', 'link or an email'), ('another', '{"address":"1 Rbno Street","suburb":"Rbvale","method":"see rbno.com"}', 'link or an email'),
      ('a long address', '{"address":"1 Rbno Street xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx","suburb":"Rbvale"}', 'too long'), ('a long agency', '{"address":"1 Rbno Street","suburb":"Rbvale","agency":"yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy"}', 'too long'), ('words for an address', '{"address":"Three keen buyers missed out on the last one","suburb":"Rbvale"}', 'house number or lot'), ('words with a number', '{"address":"3 keen buyers who missed out","suburb":"Rbvale"}', 'house number or lot'),
      ('a number for a word', '{"address":"1 Rbno Street","suburb":"Rbvale","method":7}', 'must be words')) v(l, home, why) loop
    begin j := public.claude_listings(jsonb_build_object('site', 'realestate', 'email_id', 'rb-bad-' || md5(r.l), 'received_at', (now() - interval '30 days')::text, 'homes', jsonb_build_array('{"address":"2 Rbgood Street","suburb":"Rbvale"}'::jsonb, r.home::jsonb)));
    exception when others then j := jsonb_build_object('failed', sqlerrm); end;
    CHECK(r.l || ': only that home is left out: ' || j::text, j @> '{"unread":1}' and (j->>'new')::int + (j->>'known')::int = 1 and jsonb_array_length(j->'refused') = 1 and j->'refused'->0->>'n' = '2' and j->'refused'->0->>'why' like '%' || r.why || '%' and j->'refused'->0->>'why' !~ 'Rbno'); end loop;
  CHECK('the good one was filed once, and no bad one', (select count(*) = 1 from public.for_sale_homes where address ~ '^2 Rbgood') and not exists (select 1 from public.for_sale_homes where address ~ 'Rbno|^021|buyers'));
  CHECK('an email with one that couldn''t be read says so', public.listing_short(now() - interval '1 minute') @> '[{"said":null,"listed":1,"missing":1,"unread":1}]' and (select count(*) > 0 from public.claude_filings where words like '%. 1 couldn''t be read'));
  REFUSED('none that can be kept: nothing filed', format('select public.claude_listings(%L)', jsonb_build_object('site', 'realestate', 'email_id', 'rb-mail-bad', 'received_at', t0::text, 'homes', '[{"suburb":"Rbvale"}]'::jsonb)), 'Home 1: It has no address');
  for r in select * from (values ('1 Rbok Street'), ('Flat 2, 1 Rbok Street'), ('Lot 4 Rbok Road'), ('Rbok Valley Road'), ('3 The Rboktagon'), ('12-14 Rbok St'), ('1 St.Rbok Street')) v(a) loop CHECK('an address: ' || r.a, public.listing_is_place(r.a)); end loop;
  for r in select * from (values ('Deadline sale closing'), ('Enquiries over $595,000'), ('Asking price $1,250,000'), ('1250000')) v(a) loop CHECK('a price line: ' || r.a, public.listing_line(jsonb_build_object('price', r.a), 'price', 100) = r.a); end loop;
  for r in select * from (values ('no site', '{"email_id":"rb-x","received_at":"2026-12-01T08:00:00+13:00","homes":[{"address":"1 Rbno Street","suburb":"Rbvale"}]}', 'which site'), ('no email id', '{"site":"trademe","received_at":"2026-12-01T08:00:00+13:00","homes":[]}', 'own id'), ('no time zone', '{"site":"trademe","email_id":"rb-x","received_at":"2026-12-01 08:00","homes":[]}', 'time zone'),
      ('a date that isn''t real', '{"site":"trademe","email_id":"rb-x","received_at":"2026-13-41T08:00:00Z","homes":[]}', 'real date'), ('no homes', '{"site":"trademe","email_id":"rb-x","received_at":"' || to_char(now(), 'YYYY-MM-DD') || 'T00:00:00Z","homes":[]}', 'no homes'), ('something else', '{"site":"trademe","email_id":"rb-x","received_at":"2026-12-01T08:00:00Z","homes":[],"to":"rb"}', 'are taken')) v(l, p, why) loop
    REFUSED(r.l, format('select public.claude_listings(%L)', r.p), r.why); end loop;
  CHECK('and nothing of any was kept', n0 + 1 = (select count(*) from public.for_sale_homes) and not exists (select 1 from public.listing_alerts where email_id in ('rb-mail-bad', 'rb-x')));

  delete from public.claude_filings where words like '%couldn''t be read'; update public.listing_alerts set undone_at = now() where email_id ~ '^rb-bad-';   -- so what follows counts only its own

  -- ── the link alone joins nothing ──
  declare m1 jsonb; lk text := 'https://www.realestate.co.nz/4300001/residential/sale/x'; begin
  m1 := jsonb_build_object('site', 'realestate', 'received_at', (now() - interval '30 minutes')::text);
  j := public.claude_listings(m1 || jsonb_build_object('email_id', 'rb-lk-1', 'homes', jsonb_build_array(jsonb_build_object('address', '60 Rblink Street', 'suburb', 'Rbvale', 'link', lk), jsonb_build_object('address', '62 Rblink Street', 'suburb', 'Rbvale', 'link', lk), jsonb_build_object('address', '60 Rblink St', 'suburb', 'Rbvale', 'link', lk))));
  CHECK('one link on two addresses is two homes, and the one said twice is told', j @> '{"new":2,"known":0,"twice":1,"unread":0}' and (select count(*) = 2 from public.for_sale_homes where address ~ 'Rblink'));
  update public.for_sale_homes set address = '66 Rblink Street', field_sources = field_sources || '{"address":{"source":"tim","corrected":true}}' where address = '62 Rblink Street';
  j := public.claude_listings(m1 || jsonb_build_object('email_id', 'rb-lk-2', 'homes', jsonb_build_array(jsonb_build_object('address', '62 Rblink Street', 'suburb', 'Rbvale', 'link', lk))));
  CHECK('his corrected address is still that advert''s', j @> '{"new":0,"known":1}' and not exists (select 1 from public.for_sale_homes where address = '62 Rblink Street'));
  j := public.claude_listings(m1 || '{"email_id":"rb-lk-3","homes":[{"address":"Rbroad Road","suburb":"Rbvale","link":"https://www.realestate.co.nz/4300005/a"},{"address":"Rbroad Road","suburb":"Rbvale","link":"https://www.realestate.co.nz/4300006/b"}]}');
  CHECK('two with no number on one road are two', j @> '{"new":2,"twice":0}');
  j := public.claude_listings(m1 || '{"email_id":"rb-lk-4","homes":[{"address":"Rbroad Road","suburb":"Rbvale","link":"https://www.realestate.co.nz/4300006/b"}]}'); CHECK('and the same one again is that one', j @> '{"new":0,"known":1}' and (select string_agg(address, '|' order by address) = 'Rbroad Road|Rbroad Road (B)' from public.for_sale_homes where address ~ '^Rbroad Road'));

  -- ── both emails taken back, either way round ──
  for i in 1 .. 2 loop
    nm := (80 + i) || ' Rbboth Street'; f1 := (public.claude_listings(m1 || jsonb_build_object('email_id', 'rb-two-a' || i, 'homes', jsonb_build_array(jsonb_build_object('address', nm, 'suburb', 'Rbvale'))))->>'id')::uuid;
    f2 := (public.claude_listings(m1 || jsonb_build_object('site', 'trademe', 'email_id', 'rb-two-b' || i, 'homes', jsonb_build_array(jsonb_build_object('address', nm, 'suburb', 'Rbvale'))))->>'id')::uuid;
    perform set_config('request.jwt.claims', agent, true);
    perform public.agent_claude_undo(case i when 1 then f1 else f2 end); CHECK('one taken back: the other still has it ' || i, (select status = 'for_sale' from public.for_sale_homes where address = nm));
    perform public.agent_claude_undo(case i when 1 then f2 else f1 end); CHECK('both taken back: it is off ' || i, (select status = 'withdrawn' from public.for_sale_homes where address = nm));
    perform public.agent_claude_undo(case i when 1 then f1 else f2 end, true); CHECK('either put back: it is on ' || i, (select status = 'for_sale' from public.for_sale_homes where address = nm));
    perform public.agent_claude_undo(case i when 1 then f1 else f2 end); perform set_config('request.jwt.claims', claude, true);
  end loop;

  -- ── one offered for an appraisal and not ticked ──
  insert into public.appraisal_views (title, address, prepared_for, status, prepared_on) values ('RB', '1 Rboffer Street', 'Rb', 'draft', td) returning id into x;
  insert into public.for_sale_homes (address, suburb, status, offered_for, source) values ('5 Rboffer Street', 'Rbvale', 'offered', x, 'relab') returning id into w;
  j := public.claude_listings(m1 || '{"email_id":"rb-off-1","homes":[{"address":"5 Rboffer Street","suburb":"Rbvale","beds":4}]}');
  CHECK('it stays offered, for that appraisal, and the sighting is kept', j @> '{"known":1}' and (select status = 'offered' and offered_for = x and bedrooms is null from public.for_sale_homes where id = w) and public.listing_followed(w));
  perform set_config('request.jwt.claims', agent, true);
  CHECK('and it is on the market on his listings', (select q->>'days' = '0' from jsonb_array_elements(public.agent_listings('{"tab":"market","suburb":"Rbvale"}')->'rows') q where q->>'id' = w::text));

  -- ── came off, and the same site says it again ──
  perform set_config('request.jwt.claims', claude, true); perform public.claude_listings(m1 || '{"email_id":"rb-ag-1","homes":[{"address":"6 Rbagain Street","suburb":"Rbvale"}]}'); w := (select id from public.for_sale_homes where address = '6 Rbagain Street');
  perform set_config('request.jwt.claims', agent, true); perform public.agent_listing_answer(w, 'off'); update public.for_sale_homes set field_sources = jsonb_set(field_sources, '{withdrawn,at}', to_jsonb(now() - interval '10 days')) where id = w; perform set_config('request.jwt.claims', claude, true);
  j := public.claude_listings(m1 || '{"email_id":"rb-ag-2","homes":[{"address":"6 Rbagain Street","suburb":"Rbvale"}]}'); CHECK('within two weeks with no link: still came off', j @> '{"new":0,"known":1}' and (select status = 'withdrawn' from public.for_sale_homes where id = w));
  j := public.claude_listings(m1 || '{"email_id":"rb-ag-3","homes":[{"address":"6 Rbagain Street","suburb":"Rbvale","link":"https://www.realestate.co.nz/4300009/n"}]}'); CHECK('a new link is a new listing', j @> '{"new":1}');
  update public.for_sale_homes set status = 'withdrawn' where address = '6 Rbagain Street'; update public.for_sale_homes set field_sources = field_sources || jsonb_build_object('withdrawn', jsonb_build_object('source', 'tim', 'at', now() - interval '15 days')) where address = '6 Rbagain Street';
  j := public.claude_listings(m1 || '{"email_id":"rb-ag-4","homes":[{"address":"6 Rbagain Street","suburb":"Rbvale"}]}'); CHECK('and after two weeks, without one', j @> '{"new":1}');

  -- ── the same number and street, two suburbs ──
  perform public.claude_listings(m1 || '{"email_id":"rb-sub-1","homes":[{"address":"8 Rbedge Street","suburb":"Rbvale","link":"https://www.realestate.co.nz/4300020/e"}]}'); perform public.claude_listings(m1 || '{"site":"trademe","email_id":"rb-sub-2","homes":[{"address":"8 Rbedge Street","suburb":"Rbhill"},{"address":"9 Rbedge Street","suburb":"Rbhill"}]}');
  select id into h1 from public.for_sale_homes where address = '8 Rbedge Street' and suburb = 'Rbvale'; select id into h2 from public.for_sale_homes where address = '8 Rbedge Street' and suburb = 'Rbhill'; select id into h3 from public.for_sale_homes where address = '9 Rbedge Street';
  perform set_config('request.jwt.claims', agent, true);
  CHECK('the page asks if they are one', public.agent_listing(h1)->'maybe' = jsonb_build_array(jsonb_build_object('id', h2, 'address', '8 Rbedge Street', 'suburb', 'Rbhill')) and public.agent_listing(h3)->'maybe' = '[]');
  REFUSED('another number is never the same home', format('select public.agent_listing_same(%L, %L)', h1, h3), 'same number and street');
  j := public.agent_listing_same(h1, h2); CHECK('one home, on both sites', j->'maybe' = '[]' and jsonb_array_length(j->'sites') = 2 and (select status = 'withdrawn' from public.for_sale_homes where id = h2) and public.agent_listing_same(h1, h2)->>'id' = h1::text);
  perform set_config('request.jwt.claims', claude, true); j := public.claude_listings(m1 || '{"site":"trademe","email_id":"rb-sub-3","homes":[{"address":"8 Rbedge Street","suburb":"Rbhill"}]}');
  CHECK('and the next email to say it the other way is that home', j @> '{"new":0,"known":1}' and exists (select 1 from public.listing_sightings s join public.listing_alerts a on a.id = s.alert_id where s.home_id = h1 and a.email_id = 'rb-sub-3'));
  perform set_config('request.jwt.claims', agent, true); j := public.agent_listing_same(h1, h2, true); CHECK('undone: two again', jsonb_array_length(j->'maybe') = 1 and (select status = 'for_sale' from public.for_sale_homes where id = h2));
  end;
  update public.listing_alerts set undone_at = now() where email_id ~ '^rb-(lk|two|off|ag|sub)-'; update public.for_sale_homes set status = 'withdrawn', offered_for = null where address ~ 'Rb(link|road|both|offer|again|edge|good)'; delete from public.appraisal_views where address = '1 Rboffer Street';
  delete from public.claude_filings where made->>'alert' in (select id::text from public.listing_alerts where email_id ~ '^rb-(lk|two|off|ag|sub)-'); perform set_config('request.jwt.claims', claude, true);
  select id into h1 from public.for_sale_homes where address = '40 Rbell Street'; select id into h2 from public.for_sale_homes where address = '7 Rbayle Road'; select id into h3 from public.for_sale_homes where address = '9 Rbcroft Street';
  f1 := (select id from public.claude_filings where made->>'alert' = a1::text); f2 := (select id from public.claude_filings where made->>'alert' = a2::text);

  -- ── through Claude's own way in, and its undo ──
  select id into cn from public.claude_connections where on_at is not null and off_at is null; if cn is null then insert into public.claude_connections (approved_by, on_at) values ('rb-agent@example.com', now()) returning id into cn; end if;
  update public.claude_connections set hour_at = now(), reads = 0, writes = 0 where id = cn; insert into public.claude_passes (connection_id, kind, print, ends_at) values (cn, 'access', pr, now() + interval '1 hour');
  insert into public.crm_contacts (display_name) values ('Rb Noteperson') returning id into w;
  j := public.claude_do(pr, 'add_note', jsonb_build_object('about', jsonb_build_array('person:' || w), 'words', 'Rb a note of Tim''s'));
  j2 := public.claude_do(pr, 'add_listings', jsonb_build_object('site', 'realestate', 'email_id', 'rb-mail-3', 'received_at', now()::text, 'said', '1', 'homes', '[{"address":"12 Rbundo Street","suburb":"Maori Hill"},{"address":"14 Rbundo Street","suburb":"Maori Hill"}]'::jsonb));
  CHECK('filed through claude_do', j2->'ok' @> '{"new":2,"missing":0}'); x := (j2->'ok'->>'id')::uuid;
  CHECK('a refusal is in words', public.claude_do(pr, 'add_listings', '{"site":"x"}')->>'words' like 'Say which site%');
  CHECK('undo that (no id) is the note, never the morning''s listings', public.claude_do(pr, 'undo', '{}')->'ok'->>'words' like 'Rb a note%' and (select state = 'in' from public.claude_filings where id = x));
  perform set_config('request.jwt.claims', agent, true); w := (select id from public.for_sale_homes where address = '14 Rbundo Street'); perform public.agent_for_sale_save(w, '{"note":"Rb drove past"}');
  perform set_config('request.jwt.claims', claude, true); j := public.claude_do(pr, 'undo', jsonb_build_object('id', x));
  CHECK('undone by its id: the one he touched stays', j->'ok'->>'state' = 'undone' and (select status = 'withdrawn' and field_sources->'withdrawn'->>'why' = 'removed' from public.for_sale_homes where address = '12 Rbundo Street') and (select status = 'for_sale' from public.for_sale_homes where id = w) and (select undone_at is not null from public.listing_alerts where email_id = 'rb-mail-3'));
  perform set_config('request.jwt.claims', agent, true); j := public.agent_claude_undo(x, true);
  CHECK('put back', j->>'state' = 'in' and (select status = 'for_sale' and not field_sources ? 'withdrawn' from public.for_sale_homes where address = '12 Rbundo Street') and (select undone_at is null from public.listing_alerts where email_id = 'rb-mail-3') and not exists (select 1 from public.claude_filings where id = x and made ? 'gone'));
  perform public.agent_claude_undo(x); perform set_config('request.jwt.claims', claude, true);
  j := public.claude_listings(jsonb_build_object('site', 'realestate', 'email_id', 'rb-mail-3', 'received_at', now()::text, 'homes', '[{"address":"12 Rbundo Street","suburb":"Maori Hill"}]'::jsonb));
  CHECK('an undone email can be filed again', j @> '{"new":1}' and (select count(*) = 2 from public.for_sale_homes where address = '12 Rbundo Street'));
  perform set_config('request.jwt.claims', agent, true);
  REFUSED('and then the first can''t go back', format('select public.agent_claude_undo(%L, true)', x), 'filed again since');

  -- ── Home ──
  update public.listing_settings set looked_at = now() - interval '1 minute' where id;   -- everything here happens at one moment
  j := public.agent_listings_home();
  CHECK('new in his suburbs, the rest counted, what is missing', (j->>'mine_n')::int = 4 and (j->>'rest_n')::int = 1 and jsonb_array_length(j->'mine') = 4 and j->'short' @> '[{"site":"realestate","said":5,"listed":3,"missing":2}]' and jsonb_array_length(j->'short') = 1 and j->'run' = 'null');
  update public.listing_settings set looked_at = now() + interval '1 second' where id;
  j := public.agent_listings_home(); CHECK('he has looked: nothing new', j->'mine' = '[]' and j->'mine_n' = '0' and j->'rest_n' = '0' and j->'short' = '[]');
  perform public.agent_listings_looked(); CHECK('looked now', (select looked_at = now() from public.listing_settings));
  CHECK('his list of suburbs, spelt the portal''s way, once each', public.agent_listing_suburbs(array['st clair', 'Saint clair', ' ', 'Rbvale']) in ('["Saint clair", "Rbvale"]', '["Saint Clair", "Rbvale"]'));
  REFUSED('a suburb that isn''t one', $q$select public.agent_listing_suburbs(array['12 Rb'])$q$, 'suburbs only');
  perform public.agent_listing_suburbs(array['Maori Hill', 'Saint Clair']);
  -- ── the list ──
  j := public.agent_listings('{"tab":"new"}'); CHECK('new, his suburbs first', (j->>'total')::int = 5 and j->'rows'->4->>'address' = '9 Rbcroft Street' and j->'suburbs'->0->>'mine' = 'true');
  j := public.agent_listings('{"tab":"market","suburb":"St Clair"}'); CHECK('by suburb', j->'total' = '1' and j->'rows'->0->>'address' = '7 Rbayle Road');
  j := public.agent_listings('{"tab":"market","agency":"RB harbour realty"}'); CHECK('by agency', j->'total' = '1' and j->'rows'->0->>'id' = h1::text and j->'agencies' @> '[{"name":"Rb Harbour Realty","n":1}]');
  REFUSED('a tab that isn''t there', $q$select public.agent_listings('{"tab":"x"}')$q$, 'Choose');

  -- ── by hand, through the same engine ──
  j := public.agent_listing_add('{"address":"3 Rbhand Street","suburb":"Maori Hill","agency":"Rb Southern Homes","method":"By negotiation"}');
  CHECK('by hand', j->'known' = 'false' and j->>'status' = 'for_sale' and j->'sites'->0->>'site' = 'hand' and (select source = 'tim' from public.for_sale_homes where id = (j->>'id')::uuid));
  CHECK('by hand again: the same home', public.agent_listing_add('{"address":"3 Rbhand St, Maori Hill","suburb":"Maori Hill"}') @> jsonb_build_object('known', true, 'id', j->>'id'));
  REFUSED('by hand with a link', $q$select public.agent_listing_add('{"address":"3 Rbhand Street","suburb":"Maori Hill","link":"x"}')$q$, 'method only');

  -- ── 12 weeks, and what he says ──
  CHECK('nothing to ask yet', public.agent_listings('{"tab":"unsold"}')->'total' = '0');
  update public.for_sale_homes set listed_on = td - 84 where id = h1; update public.for_sale_homes set listed_on = td - 83 where id = h2;
  j := public.agent_listings('{"tab":"unsold"}'); CHECK('84 days asks, 83 doesn''t', j->'total' = '1' and j->'rows'->0 @> jsonb_build_object('id', h1, 'ask', true, 'off', false, 'days', 84) and public.agent_listings_home()->'unsold' = '{"ask":1,"off":0}');
  CHECK('his other list never asks it too', (public.for_sale_rows_json(array[h1])->0->>'ask')::boolean = false and not exists (select 1 from jsonb_array_elements(public.agent_for_sale_list('{"q":"rbell"}')->'rows') q where (q->>'ask')::boolean));
  perform public.agent_listing_answer(h1, 'still'); CHECK('still for sale: not asked again for 84 days', (public.agent_listings('{"tab":"unsold"}')->'rows'->0->>'ask')::boolean = false and public.agent_listings_home()->'unsold' = '{"ask":0,"off":0}');
  j := public.agent_listing_answer(h1, 'off'); CHECK('came off', j->>'status' = 'withdrawn' and j->>'off_on' = td::text and j->'days' = 'null' and public.agent_listings('{"tab":"unsold"}')->'rows'->0 @> '{"off":true,"out":false}');
  perform public.agent_listing_answer(h1, 'not_now'); CHECK('not now: put away', public.agent_listings('{"tab":"unsold"}')->'total' = '0');
  perform public.agent_listing_answer(h1, 'back'); CHECK('undo of not now', public.agent_listings('{"tab":"unsold"}')->'total' = '1' and (select status = 'withdrawn' from public.for_sale_homes where id = h1));
  perform public.agent_listing_answer(h1, 'back'); CHECK('undo of came off', (select status = 'for_sale' from public.for_sale_homes where id = h1));
  perform public.agent_listing_answer(h1, 'sold'); CHECK('sold: off every list, no sale tied', (select status = 'sold' and sale_id is null from public.for_sale_homes where id = h1) and public.agent_listings('{"tab":"unsold"}')->'total' = '0');
  perform public.agent_listing_answer(h1, 'back'); CHECK('undo of sold', (select status = 'for_sale' from public.for_sale_homes where id = h1));
  REFUSED('an answer that isn''t one', format('select public.agent_listing_answer(%L, ''gone'')', h1), 'Choose one');
  REFUSED('not now for one that is on the market', format('select public.agent_listing_answer(%L, ''not_now'')', h1), 'came off can wait');
  update public.for_sale_homes set created_at = now() - interval '100 days' where id = h1;
  -- came off, then seen again: an old advert is not a new listing, a new one is
  perform public.agent_listing_answer(h1, 'off'); update public.for_sale_homes set field_sources = jsonb_set(field_sources, '{withdrawn,at}', to_jsonb(now() - interval '40 days')) where id = h1;
  perform set_config('request.jwt.claims', claude, true);
  j := public.claude_listings(jsonb_build_object('site', 'realestate', 'email_id', 'rb-mail-4', 'received_at', now()::text, 'homes', '[{"address":"40 Rbell Street","suburb":"Maori Hill","link":"https://www.realestate.co.nz/4200001/residential/sale/40-rbell-street"}]'::jsonb));
  CHECK('the same advert again: still came off', j @> '{"new":0,"known":1}' and (select status = 'withdrawn' from public.for_sale_homes where id = h1));
  j := public.claude_listings(jsonb_build_object('site', 'realestate', 'email_id', 'rb-mail-5', 'received_at', now()::text, 'homes', '[{"address":"40 Rbell Street","suburb":"Maori Hill","link":"https://www.realestate.co.nz/4299999/residential/sale/40-rbell-street"}]'::jsonb));
  CHECK('a fresh advert: a new listing, and the old one stops asking for a visit', j @> '{"new":1}' and (select count(*) = 1 from public.for_sale_homes where address = '40 Rbell Street' and status = 'for_sale') and not exists (select 1 from public.listing_unsold() q where q.id = h1));
  perform set_config('request.jwt.claims', agent, true); select id into h1 from public.for_sale_homes where address = '40 Rbell Street' and status = 'for_sale';

  -- ── his For-sale list and the appraisal's panel ──
  CHECK('his list can show his own, or the alerts''', not exists (select 1 from jsonb_array_elements(public.agent_for_sale_list('{"from":"mine"}')->'rows') q where q->>'address' ~ '^9 Rbcroft') and exists (select 1 from jsonb_array_elements(public.agent_for_sale_list('{"from":"alert"}')->'rows') q where q->>'address' ~ '^9 Rbcroft') and exists (select 1 from jsonb_array_elements(public.agent_for_sale_list('{}')->'rows') q where q->>'address' ~ '^9 Rbcroft'));
  insert into public.for_sale_homes (address, suburb, source) values ('21 Rbmine Road', 'Maori Hill', 'tim'), ('22 Rbfar Road', 'Rbvale', 'tim');
  insert into public.appraisal_views (title, address, prepared_for, status, prepared_on, setup) values ('RB', '1 Rbappr Street, Maori Hill', 'Rb', 'draft', td, '{"v":1,"suburb":"Maori Hill"}') returning id into x;
  j := public.agent_for_sale_near(x);
  CHECK('the panel: his own first, an alert''s near ones last, far ones not at all', (select bool_and(o.near <> 'alert' or o.n > y.m) from (select q.o n, q.v->>'near' near from jsonb_array_elements(j->'rows') with ordinality q(v, o)) o, (select max(q.o) m from jsonb_array_elements(j->'rows') with ordinality q(v, o) where q.v->>'near' <> 'alert') y)
    and exists (select 1 from jsonb_array_elements(j->'rows') q where q->>'address' = '40 Rbell Street' and q->>'near' = 'alert') and exists (select 1 from jsonb_array_elements(j->'rows') q where q->>'address' = '22 Rbfar Road') and not exists (select 1 from jsonb_array_elements(j->'rows') q where q->>'address' = '9 Rbcroft Street'));
  perform public.agent_for_sale_request(x, array['9 Rbcroft Street, Rbvale']); CHECK('asked for by name, it is his', (select source = 'tim' from public.for_sale_homes where id = h3) and exists (select 1 from jsonb_array_elements(public.agent_for_sale_near(x)->'rows') q where q->>'address' = '9 Rbcroft Street' and q->>'near' = 'other'));
  j := public.agent_for_sale_offer(x, '{"format":"mre.comps/1","source":"relab","gathered_at":"2026-12-20T00:00:00Z","comps":[{"status":"listed","address":"7 Rbayle Road","suburb":"Saint Clair","floor_m2":90}]}');
  CHECK('in a pack, it is his', (select source = 'relab' and floor_m2 = 90 and price = 650000 from public.for_sale_homes where id = h2));

  -- ══ do not contact: every mark, one at a time. Each door has its own, and the answer says out and nothing of why ══
  update public.for_sale_homes set status = 'withdrawn' where address = '40A Rbell Street';
  d := array(select g.g || ' Rbell Street' from generate_series(1, 44) g(g)) || array['50A Rbell Street', '51 Rbell Street'];
  CHECK('nobody marked: nobody out, and the listed home is', not exists (select 1 from jsonb_array_elements(public.agent_door_marks(h1, d)) q where (q->>'out')::boolean) and (select string_agg(q->>'a', '|') = '40 Rbell Street' from jsonb_array_elements(public.agent_door_marks(h1, d)) q where (q->>'listed')::boolean));
  perform set_config('app.lead_make', 'on', true);   -- homes with no file, as a lead makes them
  -- 1 a stop on the address, spelt another way, in another suburb
  insert into public.outreach_stops (names, folds, address, addr_key, asked_on, created_by) values ('Rb Aone', array['rb aone'], '1 Rbell St, Roslyn', public.sales_addr_key('1 Rbell St', 'Roslyn'), td, 'rb');
  -- 2 a stop with only its key
  insert into public.outreach_stops (names, folds, address, addr_key, asked_on, created_by) values ('Rb Atwo', array['rb atwo'], '', public.sales_addr_key('2 Rbell Street', 'Maori Hill'), td, 'rb');
  -- 3 the owner is marked do not contact, 4 has died, 5 a tenant
  for i, nm in select * from (values (3, 'do_not_contact'), (4, 'deceased'), (5, 'do_not_contact')) v loop
    insert into public.properties (address, profile_only) values (i || ' Rbell Street, Maori Hill', true) returning id into x; insert into public.crm_contacts (display_name, first_name, last_name) values ('Rbo' || i || ' Rbsur' || i, 'Rbo' || i, 'Rbsur' || i) returning id into c;
    insert into public.crm_property_links (contact_id, property_id, role) values (c, x, case i when 5 then 'tenant' else 'owner' end); update public.crm_contacts set status = nm where id = c; end loop;
  -- 6 marked by name only, and somebody of that name is the owner on the title
  insert into public.properties (address, profile_only, owners_on_title) values ('6 Rbell Street, Maori Hill', true, 'Quilla Rbsix and Tom Rbsix'); insert into public.outreach_stops (names, folds, name_words, asked_on, created_by) values ('Quilla Rbsix', array['quilla rbsix'], array['quilla', 'rbsix'], td, 'rb');
  -- 7 a person on the home's file, with a marked record of the same name somewhere else
  insert into public.properties (address) values ('7 Rbell Street, Maori Hill') returning id into x; insert into public.property_people (property_id, legal_name) values (x, 'Zedda Rbseven'); insert into public.crm_contacts (display_name, status) values ('Zedda Rbseven', 'do_not_contact');
  -- 8 a letter filed there that is held
  insert into public.outreach_batches (batch_key, name, kind, suburb, created_by) values ('rb-batch-1', 'RB letters', 'letter', 'Maori Hill', 'rb') returning id into w;
  insert into public.outreach_rows (batch_id, walk, address, suburb, addr_key, flags) values (w, 1, '8 Rbell Street', 'Maori Hill', public.sales_addr_key('8 Rbell Street', 'Maori Hill'), '[{"code":"maybe"}]');
  -- 9 LockedOn's marked row, waiting in To check, by address
  insert into public.lockedon_records (kind, lockedon_id, fields, said_at, state, came) values ('client', 'rb-9', '{"dnc":"true","address":"9 Rbell Street, Maori Hill","name":"Rb Nine"}', now(), 'check', 'file');
  -- 10 the same, tied to the home
  insert into public.properties (address, profile_only) values ('10 Rbell Street, Maori Hill', true) returning id into x; insert into public.lockedon_records (kind, lockedon_id, fields, said_at, state, came, property_id) values ('client', 'rb-10', '{"dnc":"true"}', now(), 'check', 'file', x);
  -- 11 LockedOn's mark on its owner, still being asked about
  insert into public.properties (address, profile_only) values ('11 Rbell Street, Maori Hill', true) returning id into x; insert into public.crm_contacts (display_name) values ('Rbel Rbeleven') returning id into c; insert into public.crm_property_links (contact_id, property_id, role) values (c, x, 'owner'); insert into public.lockedon_records (kind, lockedon_id, said_at, state, came, contact_id) values ('mark', c::text, now(), 'check', 'file', c);
  -- 12 a person with a stop, whom he met at that door
  insert into public.crm_contacts (display_name) values ('Rbtw Rbtwelve') returning id into c; insert into public.outreach_stops (names, folds, contact_id, asked_on, created_by) values ('Rb Another Spelling', array['rb another spelling'], c, td, 'rb');
  insert into public.crm_communications (channel, direction, occurred_at, subject, source, client_key, met) values ('door_knock', 'out', now() - interval '60 days', 'Met', 'portal', 'rb-met-key-12', '{"place":"12 Rbell Street, Maori Hill"}') returning id into x; insert into public.crm_communication_links (communication_id, contact_id) values (x, c);
  -- 13 a flat at the building; 36A where 36A isn't a door of its own here; 20 in a range; 41, its number written by a hyphen
  insert into public.outreach_stops (names, folds, address, asked_on, created_by) select 'Rb ' || q, array['rb ' || lower(q)], q, td, 'rb' from unnest(array['2/13 Rbell Street, Maori Hill', '36A Rbell Street, Maori Hill', '18–22 Rbell Street, Maori Hill', 'Flat 1, 41 Rbell Street, Maori Hill', '42 Rbell Street Maori Hill', '50 Rbell Street', '50A Rbell Street']) q;
  -- a marked owner who moved out, and one of a lead
  insert into public.properties (address, profile_only) values ('43 Rbell Street, Maori Hill', true) returning id into x; insert into public.crm_contacts (display_name, status) values ('Rbmo Rbmoved', 'do_not_contact') returning id into c; insert into public.crm_property_links (contact_id, property_id, role, is_current) values (c, x, 'owner', false);
  insert into public.properties (address, profile_only) values ('44 Rbell Street, Maori Hill', true) returning id into x; insert into public.crm_contacts (display_name, status) values ('Rble Rblead', 'do_not_contact') returning id into c; insert into public.leads (kind, property_id, contact_id) values ('seller', x, c);
  -- and ones that don't count: lifted; another street of a like name; he said "Different person"
  insert into public.outreach_stops (names, folds, address, asked_on, created_by, lifted_at, lifted_by) values ('Rb Lifted', array['rb lifted'], '30 Rbell Street', td, 'rb', now(), 'rb'); insert into public.outreach_stops (names, folds, address, asked_on, created_by) values ('Rb Elsewhere', array['rb elsewhere'], '31 Rbellevue Street', td, 'rb'), ('Rb Elsewhere', array['rb elsewheree'], '31 Rbell Road', td, 'rb');
  insert into public.outreach_stops (names, folds, name_words, asked_on, created_by) values ('Same Rbname', array['same rbname'], array['same', 'rbname'], td, 'rb') returning id into st;
  insert into public.outreach_rows (batch_id, walk, address, suburb, addr_key, folds, name_words, delivered_on, flags) values (w, 2, '32 Rbell Street', 'Maori Hill', public.sales_addr_key('32 Rbell Street', 'Maori Hill'), array['same rbname'], array['same', 'rbname'], td - 70, jsonb_build_array(jsonb_build_object('code', 'maybe', 'stop', st, 'ok', true))),
    (w, 3, '33 Rbell Street', 'Maori Hill', public.sales_addr_key('33 Rbell Street', 'Maori Hill'), array['same rbname'], array['same', 'rbname'], td - 70, '[]');
  j := public.agent_door_marks(h1, d); select string_agg(split_part(q->>'a', ' ', 1), ',' order by o) into outs from jsonb_array_elements(j) with ordinality q(q, o) where (q->>'out')::boolean;
  CHECK('every mark leaves its door out, and no other door: ' || coalesce(outs, 'none'), outs = '1,2,3,4,5,6,7,8,9,10,11,12,13,18,19,20,21,22,33,36,41,42,44,50A');
  CHECK('it never says why', not exists (select 1 from jsonb_array_elements(j) q where (q->>'out')::boolean and (select count(*) from jsonb_object_keys(q)) <> 2));
  CHECK('one that moved out is not that door''s, unless their name is on it', j->42->>'out' = 'false');
  -- 36 with 36A a door of its own: the mark is only 36A's
  j := public.agent_door_marks(h1, array['36 Rbell Street', '36A Rbell Street', '36B Rbell Street']); CHECK('36A''s mark is 36A''s when it is a door here', j->0->>'out' = 'false' and j->1->>'out' = 'true' and j->2->>'out' = 'false');
  j := public.agent_door_marks(h1, array['36B Rbell Street']); CHECK('and every door of that number''s when it isn''t', j->0->>'out' = 'true');

  j := public.agent_door_marks(h1, array['16-20 Rbell Street', '14-16 Rbell Street']); CHECK('a door that is a range has every number in it', j->0->>'out' = 'true' and j->1->>'out' = 'false');

  -- ── what he knows ──
  insert into public.properties (address, profile_only) values ('34 Rbell Street, Maori Hill', true) returning id into x; insert into public.crm_contacts (display_name, first_name) values ('Patty Rbmet', 'Patty') returning id into c; insert into public.crm_property_links (contact_id, property_id, role) values (c, x, 'owner');
  insert into public.crm_communications (channel, direction, occurred_at, subject, source, client_key, met) values ('door_knock', 'out', now() - interval '60 days', 'Met', 'portal', 'rb-met-key-34', '{"place":"34 Rbell Street, Maori Hill"}') returning id into w; insert into public.crm_communication_links (communication_id, contact_id, property_id) values (w, c, x);
  j := public.agent_door_marks(h1, array['34 Rbell Street', '32 Rbell Street', '35 Rbell Street']);
  CHECK('met, letter, nothing', j->0->'know' @> '[{"what":"met","name":"Patty Rbmet"}]' and jsonb_array_length(j->0->'know') = 1 and j->1->'know' = jsonb_build_array(jsonb_build_object('what', 'letter', 'on', td - 70)) and j->2->'know' = '[]');
  REFUSED('more doors than a street side', format('select public.agent_door_marks(%L, %L)', h1, array(select g.g || ' Rbell Street' from generate_series(1, 61) g(g))), 'Too many');
  CHECK('a door that can''t be read for certain is out', not exists (select 1 from jsonb_array_elements(public.agent_door_marks(h1, array['Rbell Street', '30 x 35 Rbell Street', 'Corner of 35 Rbell Street and Rbother Road', '35'])) q where q->>'out' <> 'true') and public.agent_door_marks(h1, array['35 Rbell Street'])->0->>'out' = 'false');

  -- ══ every way a door is written, each on a street of its own: on a stop, on a held letter, as the home of somebody marked, and on a listing (door-spellings.json) ══
  declare sp jsonb := $q$__SPELLINGS__$q$; wrong text; ds text[]; begin
  CHECK('how each is read: ' || coalesce((select string_agg(v->>0 || ' > ' || array_to_string(q.toks, ' '), '; ') from jsonb_array_elements(sp) v, public.door_read(v->>0) q where coalesce(v->>1, '') <> upper(array_to_string(q.toks, ' ')) or (v->>1 is not null and not q.clean)), 'right'),
    not exists (select 1 from jsonb_array_elements(sp) v, public.door_read(v->>0) q where coalesce(v->>1, '') <> upper(array_to_string(q.toks, ' ')) or (v->>1 is not null and not q.clean)));
  for i in 1 .. 4 loop
    for r in select replace(v->>0, 'vtest', 'v' || chr(96 + i) || translate(lpad(o::text, 2, '0'), '0123456789', 'bcdfghjklm') || 'q') a, o from jsonb_array_elements(sp) with ordinality q(v, o) where v->>1 is not null loop
      if i = 1 then insert into public.outreach_stops (names, folds, address, asked_on, created_by) values ('Rvs ' || r.o, array['rvs ' || r.o], r.a, td, 'rb');
      elsif i = 2 then insert into public.outreach_rows (batch_id, walk, address, suburb, addr_key, flags) values ((select id from public.outreach_batches where batch_key = 'rb-batch-1'), 100 + r.o, r.a, '', 'rvs' || r.o, '[{"code":"stop"}]');
      elsif i = 3 then insert into public.properties (address, profile_only) values (r.a, true) returning id into x; insert into public.crm_contacts (display_name, status) values ('Rvp Number' || r.o, 'do_not_contact') returning id into c; insert into public.crm_property_links (contact_id, property_id, role) values (c, x, 'owner');
      else insert into public.for_sale_homes (address, suburb, source) values (r.a, '', 'tim'); end if;
    end loop;
    select array_agg(n || ' ' || t.st order by t.o, n) into ds from (select o, coalesce((regexp_match(replace(v->>0, 'vtest', 'v' || chr(96 + i) || translate(lpad(o::text, 2, '0'), '0123456789', 'bcdfghjklm') || 'q'), '((?:The )?\S*Rv\S+(?: (?:Street|St|Terr|Cresc|Drv|Plc|Hway|Esplanade))?)'))[1], '') st from jsonb_array_elements(sp) with ordinality q(v, o) where v->>1 is not null) t, unnest(array['12', '13', '14', '14A', '14B', '14C', '15', '16', '17']) n;
    ds := array(select replace(q, ',', '') from unnest(ds) with ordinality z(q, o) order by o);
    j := public.door_marks(ds, '');
    select string_agg(g.a || ' > ' || coalesce(g.got, 'none'), '; ') into wrong from (select q.v->>0 a, array_remove(string_to_array(q.v->>1, ' '), '2') want, (select string_agg(split_part(m->>'a', ' ', 1), ' ' order by k) from jsonb_array_elements(j) with ordinality z(m, k) where (k - 1) / 9 + 1 = q.o and case when i < 4 then (m->>'out')::boolean else coalesce((m->>'listed')::boolean, true) end) got from jsonb_array_elements(sp) with ordinality q(v, o) where q.v->>1 is not null) g
      where (select array_agg(t order by t) from unnest(g.want) t) is distinct from (select array_agg(t order by t) from unnest(string_to_array(g.got, ' ')) t);
    CHECK('written on a ' || (array['stop', 'letter', 'home', 'listing'])[i] || ', each marks the doors it covers and no other: ' || coalesce(wrong, 'right'), wrong is null);
  end loop; end;
  -- and ones that can't be read cleanly, and a street written its own way
  insert into public.outreach_stops (names, folds, address, asked_on, created_by) select 'Rvl ' || q, array['rvl ' || q], a, td, 'rb' from unnest(array['Corner Rvloose St and Foo Rd, 14', '15 Rvloose', '16 Rvloose Stret', 'Rvloose St, the green one at 17 by the shop', '18 O’Rvhara St', '19 Rv-hyphen Street', '20 Rvtwowords Street', '21 Rv One Word Street', '22 Rvbare', 'Rvold Court, 24 Rvbare']) with ordinality z(a, q);
  j := public.door_marks(array['14 Rvloose Street', '15 Rvloose Street', '16 Rvloose Street', '17 Rvloose Street', '18 ORvhara Street', '19 Rvhyphen Street', '20 Rv Two Words Street', '21 RvOneWord Street', '22 Rvbare Street', '24 Rvbare Street', '23 Rvloose Street', '14 Rvother Street'], '');
  CHECK('any of those leaves its door out: ' || (select string_agg(q->>'a', '; ') from jsonb_array_elements(j) q where q->>'out' = 'true'), (select string_agg(q->>'out', ',' order by o) = 'true,true,true,true,true,true,true,true,true,true,false,false' from jsonb_array_elements(j) with ordinality z(q, o)));
  -- two records of one home, joined: a mark on either address is both doors'
  insert into public.properties (address, profile_only) values ('7 Rvnew Street', true) returning id into x; insert into public.properties (address, profile_only, replaced_by) values ('50 Rvold Street', true, x), ('52 Rvolder Street', true, x);
  insert into public.outreach_stops (names, folds, address, asked_on, created_by) values ('Rv Joined', array['rv joined'], '50 Rvold Street', td, 'rb'); j := public.door_marks(array['7 Rvnew Street', '52 Rvolder Street', '8 Rvnew Street'], '');
  CHECK('joined records: the other addresses are marked', j->0->>'out' = 'true' and j->1->>'out' = 'true' and j->2->>'out' = 'false');
  -- doors on several streets at once: 36A on one street is no letter of 36 on another
  insert into public.outreach_stops (names, folds, address, asked_on, created_by) values ('Rv Many', array['rv many'], '36A Rvmany Street', td, 'rb'); CHECK('each street by itself', public.door_marks(array['36 Rvmany Street, Rbvale', '36A Rvelse Street, Rbvale'], null)->0->>'out' = 'true');

  -- ══ a run ══
  select jsonb_build_object('home', h1, 'size', 20, 'key', 'rb-run-key-1', 'doors', jsonb_agg(jsonb_build_object('a', q.g || ' Rbell Street', 'side', 'own', 'flats', case when q.g = 38 then 4 end, 'why', 'x') order by q.o)) into j2 from unnest(array[36, 38, 40, 34, 35, 37]) with ordinality q(g, o);
  j := public.agent_door_run_start(j2); run := (j->>'id')::uuid;
  CHECK('started, 36 left out and the home for sale not a door', j->'already' = 'false' and jsonb_array_length(j->'doors') = 6 and j->'doors'->0->>'out' = 'true' and j->'doors'->2->>'listed' = 'true' and j->'doors'->1->>'flats' = '4' and not exists (select 1 from public.door_runs q, jsonb_array_elements(q.doors) e where q.id = run and e ? 'why'));
  update public.door_runs set started_at = now() - interval '1 hour' where id = run;   -- everything here happens at one moment
  CHECK('the run keeps no mark', (select doors::text !~ 'out|know' from public.door_runs where id = run));
  CHECK('the same key, and another key for that home: the same run', public.agent_door_run_start(j2) @> jsonb_build_object('id', run, 'already', true) and public.agent_door_run_start(j2 || '{"key":"rb-run-key-2"}') @> jsonb_build_object('id', run, 'already', true));
  CHECK('Home says it is unfinished', public.agent_listings_home()->'run'->>'id' = run::text); CHECK('and names every run not ended, for a phone to let any other go', public.agent_listings_home()->'open' @> to_jsonb(array[run]) and jsonb_array_length(public.agent_listings_home()->'open') = (select count(*) from public.door_runs where ended_at is null));
  -- marked after it started: gone the next time it opens
  insert into public.outreach_stops (names, folds, address, asked_on, created_by) values ('Rb Later', array['rb later'], '35 Rbell Street, Maori Hill', td, 'rb');
  CHECK('marked since: out when it opens', public.agent_door_run(run)->'doors'->4->>'out' = 'true');
  j := public.agent_door_tick(jsonb_build_object('key', 'rb-tick-key-1', 'run', run, 'door', '38 Rbell Street', 'result', 'nobody', 'at', now() - interval '1 minute')); CHECK('nobody home', j @> '{"already":false,"result":"nobody"}' and j ? 'id');
  CHECK('the same tap again', public.agent_door_tick(jsonb_build_object('key', 'rb-tick-key-1', 'run', run, 'door', '38 Rbell Street', 'result', 'nobody')) @> jsonb_build_object('id', j->>'id', 'already', true));
  perform public.agent_door_tick(jsonb_build_object('key', 'rb-tick-key-2', 'run', run, 'door', '38 Rbell Street', 'result', 'talked', 'met_key', 'rb-met-later', 'at', now())); perform public.agent_door_tick(jsonb_build_object('key', 'rb-tick-key-3', 'run', run, 'door', '38 Rbell Street', 'result', 'card', 'at', now() - interval '30 seconds'));
  CHECK('the newest tap is what the door says, whatever order they come in', public.agent_door_run(run)->'doors'->1 @> '{"result":"talked","met":false}');
  perform public.agent_door_tick(jsonb_build_object('key', 'rb-tick-key-4', 'run', run, 'door', '34 Rbell Street', 'result', 'skip', 'at', now() + interval '3 days')); CHECK('a phone ahead of time', (select at = now() from public.door_knocks where client_key = 'rb-tick-key-4'));
  REFUSED('a door that isn''t on it', format('select public.agent_door_tick(%L)', jsonb_build_object('key', 'rb-tick-key-5', 'run', run, 'door', '99 Rbell Street', 'result', 'nobody')), 'isn''t on this run');
  REFUSED('no such result', format('select public.agent_door_tick(%L)', jsonb_build_object('key', 'rb-tick-key-5', 'run', run, 'door', '38 Rbell Street', 'result', 'x')), 'what happened');
  REFUSED('a tap is never changed', 'update public.door_knocks set result = ''skip'' where client_key = ''rb-tick-key-1''', '');
  -- his talk arrives: its meeting, and the lead it made
  insert into public.properties (address, profile_only) values ('38 Rbell Street, Maori Hill', true) returning id into x; insert into public.leads (kind, property_id) values ('seller', x) returning id into w; insert into public.crm_communications (channel, direction, subject, source, client_key, met) values ('door_knock', 'out', 'Met', 'portal', 'rb-met-later', '{"place":"38 Rbell Street, Maori Hill"}') returning id into c; insert into public.crm_communication_links (communication_id, lead_id) values (c, w);
  perform public.agent_door_run_end(run); CHECK('ended, and ending twice is no harm', (public.agent_door_run_end(run)->>'ok')::boolean and (select ended_at is not null from public.door_runs where id = run) and public.agent_listings_home()->'run' = 'null' and public.agent_listings_home()->'open' = '[]');
  CHECK('a late tap still lands', public.agent_door_tick(jsonb_build_object('key', 'rb-tick-key-6', 'run', run, 'door', '37 Rbell Street', 'result', 'nobody')) @> '{"already":false}');
  CHECK('another run after it', public.agent_door_run_start(j2 || '{"key":"rb-run-key-3"}')->>'id' <> run::text);
  CHECK('a run of the same key as an ended one is that one', public.agent_door_run_start(j2)->>'id' = run::text);
  REFUSED('nobody left to knock', format('select public.agent_door_run_start(%L)', jsonb_build_object('home', h2, 'size', 20, 'key', 'rb-run-key-4', 'doors', '[{"a":"1 Rbell Street"}]'::jsonb)), 'no doors left');
  REFUSED('a size that isn''t one', format('select public.agent_door_run_start(%L)', jsonb_build_object('home', h2, 'size', 25, 'key', 'rb-run-key-4', 'doors', '[{"a":"30 Rbell Street"}]'::jsonb)), '20 or 30');
  CHECK('no run left behind by those', not exists (select 1 from public.door_runs where home_id = h2));
  -- a door he knocked comes on the market
  perform set_config('request.jwt.claims', claude, true); perform public.claude_listings(jsonb_build_object('site', 'realestate', 'email_id', 'rb-mail-6', 'received_at', (now() + interval '1 hour')::text, 'homes', '[{"address":"37 Rbell Street","suburb":"Maori Hill"},{"address":"39 Rbell Street","suburb":"Maori Hill"}]'::jsonb)); perform set_config('request.jwt.claims', agent, true);
  j := public.agent_door_runs(); CHECK('is it working', j->'working' = '{"listings":1,"doors":2,"talked":1,"leads":1,"came_on":1}' and j->'runs'->1->>'id' is not null and (select count(*) = 1 from jsonb_array_elements(j->'runs') q where q->>'id' = run::text and q->>'done' = '2' and q->>'talked' = '1'));
  CHECK('and it is no door to knock now', public.agent_door_run(run)->'doors'->5->>'listed' = 'true');
  -- a marked person's home that came off is never put in front of him as worth a visit
  insert into public.outreach_stops (names, folds, address, asked_on, created_by) values ('Rb Off', array['rb off'], '40 Rbell Street', td, 'rb'); perform public.agent_listing_answer(h1, 'off');
  CHECK('and Home doesn''t count it', public.agent_listings_home()->'unsold'->>'off' = '0');
  CHECK('came off, and marked: out', (select q->>'out' = 'true' from jsonb_array_elements(public.agent_listings('{"tab":"unsold"}')->'rows') q where q->>'id' = h1::text));

  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
