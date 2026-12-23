-- Rollback test for migration 077 (tests/texts-suburbs-rollback.js puts the migration inside the block). One statement applies it, runs
-- the checks and then raises, which undoes it all: nothing is kept. Lower case reads as expected; CAPITALS or "false" mean something was
-- wrong; the first line counts them. Everything it adds is invented (people named Rbtest, emails at example.com, suburbs Rbvale, Rbhill
-- and Rbdale, mobiles 029 9999 96xx). It turns texting on inside the block only. Nothing is texted or emailed: the database only hands
-- texts to the door, which never sees these. It prints true or false only.
do $t$
declare out text := ''; j jsonb; j2 jsonb; ok boolean; v text; body text; code text; code2 text; good text; tka text; tkb text; tkc text; tkd text; sa uuid; sb uuid; la uuid; r record; q public.report_texts; b public.report_texts;
  today date := (now() at time zone 'Pacific/Auckland')::date; other text;
  six text[] := array['agent_report_signups', 'report_public_text_open', 'report_public_texts', 'report_texts_ask', 'report_texts_run', 'report_texts_state'];
  fresh text[] := array['report_text_subs_all', 'report_text_hit', 'report_text_names', 'report_text_confirm', 'report_text_sales'];
  link text := 'https://packages.dunnerstunner.co.nz/sales-report/?s=abcdefghijkl'; tail text := ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';
  ents text[]; others_before text; others_after text; t0 timestamptz; sc uuid; sd uuid; meta_before text; meta_after text; tab_before text; tab_after text; log_before text; log_after text; counts_before text; counts_after text;
begin
  -- the six, and the one dropped, must be exactly the bodies 077 was written from: stop at once if not
  if exists (select 1 from (values __MD5S__) x(n, m)
      where (select string_agg(md5(p.prosrc), ',') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = x.n) is distinct from x.m) then
    raise exception 'STOPPED: one of the functions is not the body 077 was written from, so nothing was run'; end if;
  if exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(fresh)) then raise exception 'STOPPED: 077 is here already'; end if;
  -- requests as 071 left them, one of each kind, so the change is seen over rows that are there
  good := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint);
  for r in select n, s, k from (values (1, 'checked', 'sold'), (2, 'stopped', 'sold'), (3, 'waiting', 'call')) x(n, s, k) loop
    j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbbefore', 'email', 'rb-ts-old' || r.n || '@example.com', 'stamp', good), 'rb-ts-net-o' || r.n);
    insert into public.report_texts (signup_id, kind, suburb, mobile, mobile_e164, status, checked_at, stopped_at, stop_how, consent_words, consent_at, updated_at)
    values ((j->>'id')::uuid, r.k, case when r.k = 'sold' then 'Rbvale' end, '029 9999 961' || r.n, '+64299999961' || r.n, r.s, case when r.s = 'checked' then now() - interval '1 day' end, case when r.s = 'stopped' then now() end, case when r.s = 'stopped' then 'page' end,
      case when r.k = 'sold' then 'Rb words' end, case when r.k = 'sold' then now() - interval '1 day' end, now() - interval '1 day');
    if r.n = 1 then sc := (j->>'id')::uuid; tkc := j->>'token'; perform public.report_public_report(tkc, 'rb-ts-net-o1'); end if;
  end loop;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all(six || 'report_text_sold'::text);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_before
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(six);
  select md5(coalesce(string_agg((to_jsonb(t) - 'suburbs' - 'updated_at')::text, '|' order by t.id), '')) into tab_before from public.report_texts t;
  select md5(coalesce(string_agg((to_jsonb(t) - 'lands' - 'sale_ids')::text, '|' order by t.id), '')) into log_before from public.text_log t;

  $mig$__MIGRATION__$mig$;

  -- ── what it changes, and what it leaves ──
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all(six || fresh);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_after
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(six);
  out := out || 'no other function changed: ' || (others_before = others_after) || '; the same six, with their owner, grants and security: ' || (meta_before = meta_after) || '; ';
  out := out || 'the words with a price are gone from the database: ' || (not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname = 'report_text_sold' or p.prosrc like '%report_text_sold(%'))) || '; ';
  out := out || 'the five new functions are nobody''s to call: ' || (select count(*) = 5 and not bool_or(has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')
    or has_function_privilege('service_role', p.oid, 'execute')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(fresh)) || '; ';
  select md5(coalesce(string_agg((to_jsonb(t) - 'suburbs' - 'updated_at')::text, '|' order by t.id), '')) into tab_after from public.report_texts t;
  select md5(coalesce(string_agg((to_jsonb(t) - 'lands' - 'sale_ids')::text, '|' order by t.id), '')) into log_after from public.text_log t;
  out := out || 'the requests and the texts there now are untouched but for the new list, filled from their one suburb: ' || (tab_before = tab_after and log_before = log_after
    and not exists (select 1 from public.report_texts where suburbs is distinct from case when suburb is not null then array[suburb] end) and not exists (select 1 from public.text_log where lands is not null)) || E';\n';

  -- ── the words ──
  out := out || 'the first text confirms, one suburb: ' || (public.report_text_confirm(array['Rbvale'], link) = 'You''re signed up for home sale texts in Rbvale. Tap to confirm: ' || link || tail)
    || '; two: ' || (public.report_text_names(array['Rbvale', 'Rbhill']) = 'Rbvale and Rbhill') || '; three: ' || (public.report_text_names(array['Rbvale', 'Rbhill', 'Rbdale']) = 'Rbvale, Rbhill and Rbdale')
    || '; five: ' || (public.report_text_names(array['Rbvale', 'Rbhill', 'Rbdale', 'Rba', 'Rbb']) = 'Rbvale, Rbhill and 3 more') || '; ';
  j := jsonb_build_array(jsonb_build_array(gen_random_uuid(), '4 Rbsample Lane', 'Rbvale', today, 520000, 3, 1, 1, 9, 0));
  out := out || 'one sale: the address and an invitation: ' || (public.report_text_sales(array['Rbhill', 'Rbvale'], j, link) = 'Just sold in Rbvale: 4 Rbsample Lane. See the price in your sales report: ' || link || tail) || '; ';
  j := j || jsonb_build_array(jsonb_build_array(gen_random_uuid(), '8 Rbsample Road', 'Rbvale', today, 645000, 3, 1, 1, 9, 0));
  out := out || 'two in one suburb: ' || (public.report_text_sales(array['Rbhill', 'Rbvale'], j, link) = '2 homes just sold in Rbvale: 4 Rbsample Lane; 8 Rbsample Road. See the prices in your sales report: ' || link || tail) || '; ';
  j := j || jsonb_build_array(jsonb_build_array(gen_random_uuid(), '1 Rbhill Road', 'Rbhill', today, 700000, 3, 1, 1, 9, 0));
  out := out || 'three across two suburbs, in the order chosen: ' || (public.report_text_sales(array['Rbhill', 'Rbvale'], j, link) = '3 homes just sold in Rbhill and Rbvale: 4 Rbsample Lane, Rbvale; 8 Rbsample Road, Rbvale and 1 more. See the prices in your sales report: ' || link || tail) || '; ';
  ok := true;
  for r in select n, l, m from generate_series(1, 6) n, unnest(array[5, 30, 60]) l, unnest(array[10, 60, 200]) m loop
    select jsonb_agg(jsonb_build_array(gen_random_uuid(), repeat('9', r.m), left(repeat(chr(64 + x), r.l), r.l), today, 987654, 3, 1, 1, 9, 0)) into j from generate_series(1, r.n) x;
    body := public.report_text_sales((select array_agg(left(repeat(chr(64 + x), r.l), r.l)) from generate_series(1, r.n) x), j, link);
    ok := ok and length(body) <= 306 and body like '%' || link || tail and body not like '%$%' and body not like '%987%654%';
    ok := ok and length(public.report_text_confirm((select array_agg(left(repeat(chr(64 + x), r.l), r.l)) from generate_series(1, r.n) x), link)) <= 306;
  end loop;
  out := out || 'every length within two parts (306), with the link, the sender and the way to stop, and never a price: ' || ok || E';\n';

  -- ── asking for several suburbs ──
  update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id;
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values
    ('Rbvale', today - 3, 612000, 'other', '21 Rbexample Street', 24, now() - interval '3 hours'), ('Rbhill', today - 5, 700000, 'other', '1 Rbhill Road', 10, now() - interval '3 hours'),
    ('Rbdale', today - 50, 710000, 'other', '2 Rbdale Road', 30, now() - interval '3 hours');
  delete from public.report_cache where id = 1;
  good := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint);
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbmulti', 'email', 'rb-ts-a@example.com', 'stamp', good), 'rb-ts-net-a'); tka := j->>'token'; sa := (j->>'id')::uuid;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbsingle', 'email', 'rb-ts-b@example.com', 'stamp', good), 'rb-ts-net-b'); tkb := j->>'token'; sb := (j->>'id')::uuid;
  j := public.report_public_report(tka, 'rb-ts-net-a'); perform public.report_public_report(tkb, 'rb-ts-net-b');
  select lead_id into la from public.report_signups where id = sa;
  out := out || 'the card''s words: ' || (j->'texts'->>'on' = 'true' and j->'texts'->'ask'->>'line' = 'A short text when a home sells in the suburbs you choose, with a link to see it in your report.'
    and j->'texts'->'ask'->>'words' = 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in the suburbs you choose. Reply STOP to end, free.' and j->'texts'->'suburbs' = 'null'::jsonb) || '; ';
  ok := true;
  foreach v in array array['{"suburbs": []}', '{"suburbs": ["Rbvale", "Rbnowhere"]}', '{"suburbs": ["Rbvale", null]}', '{"suburbs": [["Rbvale"]]}', '{"suburbs": "Rbvale"}', '{"suburbs": ["Rbvale", ""]}', '{}'] loop
    begin perform public.report_public_texts(tka, 'rb-ts-net-a', v::jsonb || '{"mobile": "029 9999 9601"}'); ok := false;
    exception when others then ok := ok and sqlerrm = 'Please choose a suburb from the list'; end;
  end loop;
  begin perform public.report_public_texts(tka, 'rb-ts-net-a', jsonb_build_object('mobile', '029 9999 9601', 'suburbs', (select jsonb_agg('Rbvale'::text) from generate_series(1, 201)))); ok := false;
  exception when others then ok := ok and sqlerrm = 'Please choose a suburb from the list'; end;
  out := out || 'an empty list, one not in the report, nulls and a flood refused, nothing kept: ' || (ok and not exists (select 1 from public.report_texts where signup_id = sa)) || '; ';
  j := public.report_public_texts(tka, 'rb-ts-net-a', '{"suburb": "Rbvale", "suburbs": ["Rbvale", " Rbhill ", "Rbvale"], "mobile": "029 9999 9601"}');
  body := j->'send'->>'body'; code := substring(body from '\?s=([A-Za-z0-9_-]{12}) ');
  select * into q from public.report_texts where signup_id = sa and kind = 'sold';
  out := out || 'two suburbs asked for (one twice): kept once each, in order, the first beside them, with the consent words: ' || (q.suburbs = array['Rbvale', 'Rbhill'] and q.suburb = 'Rbvale' and q.status = 'waiting'
    and q.consent_words like '%about home sales in the suburbs you choose.%' and j->'texts'->'suburbs' = '["Rbvale", "Rbhill"]'::jsonb and j->'texts'->>'suburb' = 'Rbvale') || '; ';
  out := out || 'the first text only confirms, no sale and no price: ' || (body = 'You''re signed up for home sale texts in Rbvale and Rbhill. Tap to confirm: https://packages.dunnerstunner.co.nz/sales-report/?s=' || code || tail and body !~ 'sold|\$|Rbexample') || '; ';
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-ts-1', null);
  j := public.report_public_text_open(code, 'rb-ts-net-a');
  out := out || 'its link proves the number and says which suburb to open on: ' || (j->>'ok' = 'true' and j->>'suburb' = 'Rbvale' and j->>'token' is not null and (select status = 'checked' from public.report_texts where id = q.id)) || '; ';
  j := public.report_public_texts(tkb, 'rb-ts-net-b', '{"suburb": "Rbdale", "mobile": "029 9999 9602"}');
  code2 := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-ts-2', null); perform public.report_public_text_open(code2, 'rb-ts-net-b');
  out := out || 'an older page, sending one suburb, still works: ' || (select suburb = 'Rbdale' and suburbs = array['Rbdale'] and status = 'checked' from public.report_texts where signup_id = sb) || '; ';
  j := public.report_public_texts(tka, 'rb-ts-net-a', '{"suburbs": ["Rbhill", "Rbvale", "Rbdale"]}');
  out := out || 'changed to three: kept, still on, no new text: ' || (j->>'ok' = 'true' and j->'send' = 'null'::jsonb and j->'texts'->>'state' = 'on' and j->'texts'->'suburbs' = '["Rbhill", "Rbvale", "Rbdale"]'::jsonb
    and (select suburb = 'Rbhill' and suburbs = array['Rbhill', 'Rbvale', 'Rbdale'] from public.report_texts where id = q.id)) || '; ';
  ok := false; begin update public.report_texts set suburbs = array['Rbvale'] where id = q.id; exception when check_violation then ok := true; end;
  out := out || 'the table keeps the one suburb and the list in step: ' || ok || '; ';

  j := public.report_public_texts(tkc, 'rb-ts-net-o1', '{"suburbs": ["Rbvale", "Rbhill"]}'); select * into b from public.report_texts where signup_id = sc;
  ok := b.consent_words like '%in the suburbs you choose.%' and b.consent_at = now() and b.suburbs = array['Rbvale', 'Rbhill'] and j->'send' = 'null'::jsonb;
  update public.report_texts set consent_words = 'Rb words', consent_at = now() - interval '1 day' where signup_id = sc;
  j := public.report_public_texts(tkc, 'rb-ts-net-o1', '{"suburbs": ["Rbhill"]}'); select * into b from public.report_texts where signup_id = sc;
  out := out || 'a suburb added to an older request keeps the new words and time with it; one taken off leaves them: ' || (ok and b.consent_words = 'Rb words' and b.consent_at = now() - interval '1 day' and b.suburbs = array['Rbhill']) || E';\n';
  update public.report_texts set status = 'stopped', stopped_at = now(), stop_how = 'page' where signup_id = sc;

  -- ── the daily text ──
  update public.report_texts set seen_to = now() - interval '2 hours', last_text_at = now() - interval '1 day' where signup_id in (sa, sb);
  j := public.report_texts_run();
  out := out || 'no new sale: nothing to them: ' || (not exists (select 1 from jsonb_array_elements(j->'texts') e where e->>'to' in ('+642999999601', '+642999999602'))) || '; ';
  update public.report_texts set seen_to = now() - interval '2 hours', last_text_at = now() - interval '1 day' where signup_id in (sa, sb);
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values
    ('Rbvale', today - 2, 655000, 'other', '9 Rbsample Road', 9, now() - interval '1 hour'), ('Rbhill', today - 1, 640000, 'other', '4 Rbsample Lane', 9, now() - interval '1 hour');
  delete from public.report_cache where id = 1;
  j := public.report_texts_run();
  select e->>'body', (e->>'log_id')::uuid into body, code from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999601';
  out := out || 'a sale in two of three suburbs: one text for both, the newest first, no price: ' || ((select count(*) from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999601') = 1
    and body like '2 homes just sold in Rbhill and Rbvale: 4 Rbsample Lane, Rbhill; 9 Rbsample Road, Rbvale. See the prices in your sales report: https://%' || tail and body not like '%$%' and body !~ '640|655') || '; ';
  out := out || 'its link opens on the newest sale''s suburb: ' || (select lands = 'Rbhill' and purpose = 'report_sold' from public.text_log where id = code::uuid)
    || ', and says so: ' || (public.report_public_text_open(substring(body from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-ts-net-a')->>'suburb' = 'Rbhill') || '; ';
  out := out || 'nothing to the one whose suburb had no sale: ' || (not exists (select 1 from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999602')) || '; ';
  perform public.text_log_result(code::uuid, 'rb-ts-3', null);
  j := public.report_texts_run();
  out := out || 'at most one a day: ' || (not exists (select 1 from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999601')) || '; ';
  -- the same number on two sign-ups (second review): one text a day to it, never a sale it has had, and never one lost
  update public.market_sales set created_at = now() - interval '5 days' where suburb in ('Rbvale', 'Rbhill', 'Rbdale') and address in ('21 Rbexample Street', '1 Rbhill Road', '2 Rbdale Road');
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values ('Rbvale', today - 1, 599000, 'other', '7 Rbvale Road', 9, now() - interval '30 minutes');
  delete from public.report_cache where id = 1;
  update public.report_texts set mobile = '029 9999 9601', mobile_e164 = '+642999999601', suburb = 'Rbvale', suburbs = array['Rbvale', 'Rbdale'], seen_to = now() - interval '2 hours', pending_to = null, last_text_at = null where signup_id = sb;
  j := public.report_texts_run(); select * into b from public.report_texts where signup_id = sb;
  out := out || 'a second sign-up with that number: no second text that day, and its mark waits: ' || (j->'texts' = '[]'::jsonb and b.seen_to = now() - interval '2 hours') || '; ';
  update public.text_log set created_at = created_at - interval '1 day' where to_norm = '+642999999601' and purpose = 'report_sold';
  update public.report_texts set last_text_at = now() where signup_id = sa;   -- (the first one's own turn comes after)
  j := public.report_texts_run();
  out := out || 'the next day it gets only the sale it has not had: ' || coalesce((select count(*) = 1 and min(e->>'body') like 'Just sold in Rbvale: 7 Rbvale Road. See the price in your sales report: %' from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999601'), false) || '; ';
  perform public.text_log_result((j->'texts'->0->>'log_id')::uuid, 'rb-ts-4', null);
  -- the day after: the first sign-up's turn, with that same sale still new to its own mark
  update public.text_log set created_at = created_at - interval '1 day' where to_norm = '+642999999601' and purpose = 'report_sold';
  update public.report_texts set last_text_at = null, seen_to = now() - interval '2 hours' where signup_id = sa;
  update public.report_texts set last_text_at = now() where signup_id = sb;
  j := public.report_texts_run(); select * into b from public.report_texts where signup_id = sa;
  out := out || 'and the first sign-up is not texted it again: ' || (j->'texts' = '[]'::jsonb and b.seen_to > now() - interval '1 hour') || '; ';
  -- a text that failed counts for nothing: the sale still goes
  update public.text_log set status = 'failed', error = 'Rb failure', sent_at = null where to_norm = '+642999999601' and provider_id = 'rb-ts-4';
  update public.report_texts set seen_to = now() - interval '45 minutes' where signup_id = sa;
  j := public.report_texts_run();
  out := out || 'a sale whose text failed still goes: ' || coalesce((select count(*) = 1 and min(e->>'body') like '%7 Rbvale Road%' from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999601'), false) || '; ';
  update public.text_log set created_at = created_at - interval '1 day' where to_norm = '+642999999601' and purpose = 'report_sold';

  -- (review) a long area name chosen second, with the newest sale: the run still goes
  insert into public.suburb_groups (name, suburbs, mode) values ('Rbarea ' || repeat('x', 66), array['Rblong One', 'Rblong Two'], 'one_suburb');
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values ('Rblong One', today, 599000, 'other', '1 Rblong Road', 9, now() - interval '1 hour');
  delete from public.report_cache where id = 1;
  j := public.report_public_texts(tka, 'rb-ts-net-a', jsonb_build_object('suburbs', jsonb_build_array('Rbvale', 'Rbarea ' || repeat('x', 66))));
  update public.report_texts set seen_to = now() - interval '2 hours', last_text_at = null, pending_to = null where signup_id = sa;
  update public.text_log set created_at = created_at - interval '1 day' where to_norm = '+642999999601' and purpose = 'report_sold';
  ok := false; begin j := public.report_texts_run(); ok := (select count(*) = 1 from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999601' and e->>'body' like '%1 Rblong Road%'); exception when check_violation then ok := false; end;
  out := out || 'an area with a long name goes too: ' || ok || '; ';

  -- (review) many sales and many suburbs: quick (the live project has its own thousands; a copy with few gets invented ones)
  if (select count(*) from public.market_sales) < 2000 then
    insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at)
      select 'Rbtown ' || (n % 60), today - (n % 300), 500000 + n, 'other', n || ' Rbmany Street', 9, now() - interval '3 hours' from generate_series(1, 2500) n;
  end if;
  delete from public.report_cache where id = 1; perform public.report_cache_fresh();
  select array_agg(x) into ents from (select unnest(public.report_text_entries((select c.rows from public.report_cache c where c.id = 1))) x limit 60) q;
  update public.report_texts set suburb = ents[1], suburbs = ents, seen_to = now() - interval '4 hours', last_text_at = null, pending_to = null where signup_id = sa;
  update public.text_log set created_at = created_at - interval '1 day' where to_norm = '+642999999601' and purpose = 'report_sold';
  insert into public.report_signups (token_hash, first_name, last_name, email, net_hash, via, opened_at, last_opened_at)
    select encode(extensions.digest('rb-ts-many-' || n, 'sha256'), 'hex'), 'Rbtest', 'Rbmany', 'rb-ts-many' || n || '@example.com', repeat('b', 64), 'online', now(), now() from generate_series(10, 49) n;
  insert into public.report_texts (signup_id, kind, suburb, suburbs, mobile, mobile_e164, status, checked_at, proven_at, consent_words, consent_at, seen_to)
    select g.id, 'sold', ents[1], ents, '029 9999 95' || substring(g.email from 'many(..)'), '+6429999995' || substring(g.email from 'many(..)'), 'checked', now(), now(), 'Rb words', now(), now() - interval '4 hours'
      from public.report_signups g where g.email like 'rb-ts-many%@example.com';
  -- a sale new to all of them
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) select x, today, 555000, 'other', '3 Rbnew Street', 9, now() - interval '1 hour' from unnest(public.report_text_subs(ents[2])) x limit 1;
  update public.text_log set created_at = created_at - interval '2 days' where created_at > now() - interval '1 day';   -- room under the day's 50
  delete from public.report_cache where id = 1; perform public.report_cache_fresh();
  t0 := clock_timestamp(); j := public.report_texts_run();
  out := out || 'the run for 40 people with ' || cardinality(ents) || ' suburbs each and thousands of sales, under 3 seconds: '
    || (cardinality(ents) >= 50 and (select count(*) from jsonb_array_elements(j->'texts') e where e->>'to' like '+6429999995%') = 40 and clock_timestamp() - t0 < interval '3 seconds') || ' (' || round(extract(epoch from clock_timestamp() - t0)::numeric, 1) || 's); ';
  update public.report_texts set suburb = 'Rbhill', suburbs = array['Rbhill', 'Rbvale'] where signup_id = sa;

  -- ── Tim's lead page ──
  perform set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text, true);
  j := public.agent_report_signups(la);
  perform set_config('request.jwt.claims', '', true);
  out := out || 'the lead page gets every suburb: ' || coalesce((select e->'texts'->'suburbs' = '["Rbhill", "Rbvale"]'::jsonb and e->'texts'->>'suburb' = 'Rbhill' from jsonb_array_elements(j) e where e->>'id' = sa::text), false) || '; ';
  j := public.report_public_texts(tka, 'rb-ts-net-a', '{"stop": "true"}');
  out := out || 'stop still stops it: ' || (j->'texts'->>'state' = 'stopped' and (select status = 'stopped' and stop_how = 'page' from public.report_texts where signup_id = sa)) || ';';

  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' or out is null then 'PROBLEMS: ' || coalesce((select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g'))::text, 'a check gave no answer') else 'all checks passed' end || E'\n' || coalesce(out, '');
  raise exception 'ROLLBACK %', out;
end $t$;
