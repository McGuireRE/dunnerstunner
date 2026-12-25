-- Rollback test for migration 090 (tests/sale-wording-rollback.js puts the migration inside the block). One statement applies it, runs the
-- checks and then raises, which undoes it all: nothing is kept. Lower case reads as expected; CAPITALS or "false" mean something was
-- wrong; the first line counts them. Everything it adds is invented (people named Rbtest, suburbs Rbvale, Rbhill and Rbdale, mobiles 029 9999
-- 96xx and 0297 71xxxx). Nothing is texted or emailed: the database only hands texts to the door, which never sees these. It locks the settings
-- row and the texts' rows while it runs (a few seconds). On live: run it at a quiet time, away from 9:45 to 10:30am (the day's texts) and from each
-- quarter hour (:00, :15, :30 and :45, when the replies are read): five minutes past one is a good time. It waits at most 3 seconds for any
-- lock, then stops with everything as it was ("canceling statement due to lock timeout"): run it again a few minutes later.
do $t$
declare out text := ''; j jsonb; j2 jsonb; ok boolean; v text; good text; r record; q public.report_texts; code text; today date := (now() at time zone 'Pacific/Auckland')::date; yr int := extract(year from now() at time zone 'Pacific/Auckland');
  t0 timestamptz; n int; two text[] := array['report_text_sales', 'report_texts_ask'];
  link text := 'https://portal.dunnerstunner.co.nz/sales-report/?s=abcdefghijkl'; lnk text := 'https://portal.dunnerstunner.co.nz/sales-report/?s='; tail text := ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';
  h jsonb; a jsonb; b jsonb; c jsonb; ask0 jsonb;
  others_before text; others_after text; meta_before text; meta_after text; trg_before text; trg_after text; pol_before text; pol_after text; rows_before text; rows_after text; cols int;
begin
  perform set_config('lock_timeout', '3s', true);   -- first, for this block only: never sit in front of a sign-up, a STOP or Tim
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected, so nothing was run'; end if;
  -- the two it changes must be exactly the bodies 090 was written from (078's): stop at once if not
  if exists (select 1 from (values ('report_text_sales', '2fbd16eddd6c26d76bf96f3f9e5d93e7'), ('report_texts_ask', 'fd75036cbb531ba1216251a8b8a7a890')) x(n, m)
      where (select string_agg(md5(p.prosrc), ',') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = x.n) is distinct from x.m) then
    raise exception 'STOPPED: one of the functions is not the body 090 was written from, so nothing was run'; end if;
  ask0 := public.report_texts_ask();
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all(two);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_before
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(two);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg_before from pg_trigger where not tgisinternal;
  select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) into pol_before from pg_policies x;
  select count(*) into cols from information_schema.columns z where z.table_schema = 'public';
  select md5(coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.report_texts x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.text_log x), '')
    || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.report_signups x), '')) into rows_before;

  create or replace function public.report_text_sales(p_entries text[], p_sales jsonb, p_link text) returns text language plpgsql stable set search_path = public as $$
declare n int := jsonb_array_length(coalesce(p_sales, '[]'::jsonb)); hit text[] := public.report_text_hit(p_entries, p_sales); en text; many boolean;
  tail text; t text; k int; ad text[] := '{}';
  d date; sold text[] := '{}';   -- 090
begin
  if n = 0 then raise exception 'No sale to text'; end if;
  if cardinality(hit) = 0 then hit := p_entries; end if;
  en := public.report_text_names(hit);
  many := cardinality(public.report_text_subs_all(hit)) > 1;   -- more than one suburb named: each address says which
  tail := case when n > 1 then ' See the first one and its price: ' else ' See the home and its price: ' end || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';   -- 078
  for i in 0 .. least(n, 2) - 1 loop
    ad := ad || left(public.report_text_gsm(p_sales->i->>1 || case when many then ', ' || (p_sales->i->>2) else '' end), 40);
    d := (p_sales->i->>3)::date;   -- 090
    sold := sold || coalesce(', sold ' || to_char(d, 'FMDD FMMonth') || case when extract(year from d) <> extract(year from now() at time zone 'Pacific/Auckland') then to_char(d, ' YYYY') else '' end, '');   -- 090
  end loop;
  foreach k in array case when n = 1 then array[1, -1, 0] else array[2, 1, -1, 0] end loop   -- 090: two homes, one, one without its date (-1), none
    t := case when n = 1 then 'Sale' else n || ' sales' end || ' published in ' || en || case when k = 0 then '.' else ': ' || ad[1] || case when k > 0 then sold[1] else '' end   -- 090
      || case when k = 2 then '; ' || ad[2] || sold[2] else '' end || case when n > abs(k) then ' and ' || (n - abs(k)) || ' more.' else '.' end end;   -- 090
    exit when length(t || tail) <= 306;
  end loop;
  return t || tail;
end $$;

create or replace function public.report_texts_ask() returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('heading', 'Know what''s sold near you', 'line', 'A short text when a sale is published in the suburbs you choose, with a link to see the home and its price.',   -- 090
    'note', 'Sales are published after the agent records them, so a text can come days or weeks after the sold sign.',   -- 090
    'button', 'Text me about sales near me',   -- 090
    'words', 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in the suburbs you choose. Reply STOP to end, free.',
    'call_words', 'We''ll text you to confirm. Reply STOP to end.')   -- (review) under the mobile field of "Ask Tim to call me", kept with the call
$$;

  -- ── what it changes, and what it leaves ──
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all(two);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_after
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(two);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg_after from pg_trigger where not tgisinternal;
  select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) into pol_after from pg_policies x;
  select md5(coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.report_texts x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.text_log x), '')
    || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.report_signups x), '')) into rows_after;
  out := out || 'no other function changed, none added: ' || (others_before = others_after) || '; the same two, with their owner, grants, security and volatility: ' || (meta_before = meta_after)
    || '; no trigger, policy or column changed: ' || (trg_before = trg_after and pol_before = pol_after and cols = (select count(*) from information_schema.columns z where z.table_schema = 'public'))
    || '; sign-ups, requests and texts untouched: ' || (rows_before = rows_after) || E';\n';

  -- ── the words to ask with ──
  j := public.report_texts_ask();
  out := out || 'the heading, line, small line and button: ' || (j->>'heading' = 'Know what''s sold near you' and j->>'line' = 'A short text when a sale is published in the suburbs you choose, with a link to see the home and its price.'
    and j->>'note' = 'Sales are published after the agent records them, so a text can come days or weeks after the sold sign.' and j->>'button' = 'Text me about sales near me') || '; ';
  out := out || 'the consent words and the call''s words are the same, and one key is new: ' || (j - array['heading', 'line', 'note', 'button'] = ask0 - array['heading', 'line', 'button'] and j->>'words' = ask0->>'words' and not ask0 ? 'note') || E';\n';

  -- ── the text ──
  a := jsonb_build_array(gen_random_uuid(), '12 Sample Street', 'Rbvale', make_date(yr, 1, 4), 731731, 3, 1, 1, 9, 0);
  b := jsonb_build_array(gen_random_uuid(), '3 Example Road', 'Rbvale', make_date(yr - 1, 12, 14), 812812, 3, 1, 1, 9, 0);
  c := jsonb_build_array(gen_random_uuid(), '8 Example Place', 'Rbhill', make_date(yr - 1, 12, 1), 913913, 3, 1, 1, 9, 0);
  out := out || 'one home, with its sold date: ' || (public.report_text_sales(array['Rbhill', 'Rbvale'], jsonb_build_array(a), link) = 'Sale published in Rbvale: 12 Sample Street, sold 4 January. See the home and its price: ' || link || tail) || '; ';
  out := out || 'last calendar year''s gives its year: ' || (public.report_text_sales(array['Rbvale'], jsonb_build_array(b), link) = 'Sale published in Rbvale: 3 Example Road, sold 14 December ' || (yr - 1) || '. See the home and its price: ' || link || tail) || '; ';
  out := out || 'two in one suburb, each with its own: ' || (public.report_text_sales(array['Rbvale'], jsonb_build_array(a, b), link) = '2 sales published in Rbvale: 12 Sample Street, sold 4 January; 3 Example Road, sold 14 December ' || (yr - 1) || '. See the first one and its price: ' || link || tail) || '; ';
  out := out || 'three across two suburbs: ' || (public.report_text_sales(array['Rbhill', 'Rbvale'], jsonb_build_array(a, b, c), link) = '3 sales published in Rbhill and Rbvale: 12 Sample Street, Rbvale, sold 4 January; 3 Example Road, Rbvale, sold 14 December ' || (yr - 1) || ' and 1 more. See the first one and its price: ' || link || tail) || '; ';
  out := out || 'every month in full, day with no nought: ' || ((select string_agg(substring(public.report_text_sales(array['Rbvale'], jsonb_build_array(jsonb_set(a, '{3}', to_jsonb(make_date(yr, m, 9)))), link) from ', sold 9 ([A-Za-z]+)\. '), ' ' order by m) from generate_series(1, 12) m)
    = 'January February March April May June July August September October November December') || '; ';
  out := out || 'a row with no date still goes, without one: ' || (public.report_text_sales(array['Rbvale'], jsonb_build_array(jsonb_set(a, '{3}', 'null')), link) = 'Sale published in Rbvale: 12 Sample Street. See the home and its price: ' || link || tail) || '; ';
  -- too long: a home goes first, then its date, then its address
  h := jsonb_build_array(jsonb_set(b, '{1}', to_jsonb(repeat('9', 40))), jsonb_set(b, '{1}', to_jsonb(repeat('8', 40))), jsonb_set(b, '{1}', to_jsonb(repeat('7', 40))));
  out := out || 'too long for two homes: one, with its date: ' || (public.report_text_sales(array['Rbvale'], h, link || 'xxx') = '3 sales published in Rbvale: ' || repeat('9', 40) || ', sold 14 December ' || (yr - 1) || ' and 2 more. See the first one and its price: ' || link || 'xxx' || tail) || '; ';
  out := out || 'too long for that: the address without its date: ' || (public.report_text_sales(array['Rbvale'], h, link || repeat('x', 60)) = '3 sales published in Rbvale: ' || repeat('9', 40) || ' and 2 more. See the first one and its price: ' || link || repeat('x', 60) || tail) || '; ';
  out := out || 'and then the count and the suburb: ' || (public.report_text_sales(array['Rbvale'], h, link || repeat('x', 100)) = '3 sales published in Rbvale. See the first one and its price: ' || link || repeat('x', 100) || tail) || '; ';
  ok := true; n := 0;
  for r in select z1.n, z2.l, z3.m, z4.y from generate_series(1, 6) z1(n) cross join unnest(array[5, 30, 60]) z2(l) cross join unnest(array[10, 25, 60, 200]) z3(m) cross join unnest(array[0, 1]) z4(y) loop
    select jsonb_agg(jsonb_build_array(gen_random_uuid(), repeat('9', r.m), left(repeat(chr(64 + x), r.l), r.l), make_date(yr - r.y, 9, 28), 987654, 3, 1, 1, 9, 0)) into j from generate_series(1, r.n) x;
    -- their own suburbs, and suburbs none of the homes is in (every chosen one is then named, the longest a text can start)
    foreach v in array array['A', 'P'] loop
      v := public.report_text_sales((select array_agg(left(repeat(chr(ascii(v) - 1 + x), r.l), r.l)) from generate_series(1, 6) x), j, link);
      ok := ok and length(v) <= 306 and v like '%' || link || tail and v = public.report_text_gsm(v) and v !~ '\$|987654' and v ~ '^(Sale|[2-6] sales) published in ';
      n := greatest(n, length(v));
    end loop;
  end loop;
  out := out || 'every length within two parts of plain characters (306), with the link, the sender and the way to stop, and never a price: ' || ok || ' (longest ' || n || '); ';
  out := out || 'a macron and a curly quote made plain as before: ' || (public.report_text_sales(array[E'Rb M\u0101ori'], jsonb_build_array(jsonb_set(jsonb_set(a, '{1}', to_jsonb(E'5 O\u2019Rb Street'::text)), '{2}', to_jsonb(E'Rb M\u0101ori'::text))), link) like 'Sale published in Rb Maori: 5 O''Rb Street, sold 4 January. %') || '; ';
  ok := false; begin perform public.report_text_sales(array['Rbvale'], '[]', link); exception when others then ok := sqlerrm = 'No sale to text'; end;
  out := out || 'nothing to say, nothing written: ' || ok || E';\n';

  -- ── the morning's run: texting on, nothing counted against the day, invented suburbs ──
  update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id;
  update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  delete from public.offer_hits where kind like 'report%';
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values
    ('Rbvale', today - 30, 612000, 'other', '21 Rbexample Street', 24, now() - interval '3 hours'), ('Rbhill', today - 50, 700000, 'other', '1 Rbhill Road', 10, now() - interval '3 hours');
  delete from public.report_cache where id = 1; perform public.report_cache_fresh();
  good := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint);
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbwording', 'mobile', '029 9999 9601', 'suburbs', jsonb_build_array('Rbvale', 'Rbhill'), 'stamp', good), 'rb-sw-net-1');
  out := out || 'the first text is as it was: ' || (j->'send'->>'body' like 'You''re signed up for home sale texts in Rbvale and Rbhill. Tap to confirm: ' || lnk || '%' || tail) || '; ';
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-sw-1', null);
  j := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-sw-net-1');
  out := out || 'their page is given the new words: ' || (j->>'view' = 'on' and j->'texts'->>'state' = 'on' and j->'texts'->'ask' = public.report_texts_ask()) || '; ';
  j2 := public.report_public_open('rb-sw-net-1');
  out := out || 'and so is the public page: ' || (j2->'texts'->'ask' = public.report_texts_ask()) || '; ';
  select * into q from public.report_texts where mobile_e164 = '+642999999601';
  -- published now, sold three weeks ago: the text says both
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values ('Rbvale', today - 21, 731731, 'other', '12 Rbwording Street', 24, now() - interval '1 hour');
  update public.report_texts set seen_to = now() - interval '2 hours', last_text_at = now() - interval '2 days' where id = q.id;
  delete from public.report_cache where id = 1; j := public.report_texts_run(); select e into j2 from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999601';
  code := substring(j2->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  out := out || 'the day''s text for a sale published weeks after it sold: ' || (j2->>'body' = 'Sale published in Rbvale: 12 Rbwording Street, sold ' || to_char((today - 21), 'FMDD FMMonth') || case when to_char((today - 21), 'YYYY') = to_char(now() at time zone 'Pacific/Auckland', 'YYYY') then '' else to_char((today - 21), ' YYYY') end || '. See the home and its price: ' || lnk || code || tail) || '; ';
  perform public.text_log_result((j2->>'log_id')::uuid, 'rb-sw-2', null); j := public.report_public_text_open(code, 'rb-sw-net-1');
  out := out || 'its link opens that home, with its sold date for the page: ' || (j->>'view' = 'home' and j->'home'->>1 = '12 Rbwording Street' and j->'home'->>3 = (today - 21)::text) || '; ';
  out := out || 'no text written here says the old words: ' || (not exists (select 1 from public.text_log where created_at >= now() and body ~* 'just sold|the moment|home sells')) || E';\n';

  -- ── quick with thousands ──
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  if (select count(*) from public.market_sales) < 2000 then
    insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) select 'Rbtown ' || (x % 60), today - (x % 300), 500000 + x, 'other', x || ' Rbmany Street', 9, now() - interval '3 hours' from generate_series(1, 2500) x;
  end if;
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) select 'Rbvale', today - 20 - x, 500000 + x, 'other', x || ' Rbquick Street', 9, now() - interval '30 minutes' from generate_series(1, 3) x;
  delete from public.report_cache where id = 1; perform public.report_cache_fresh();
  insert into public.report_signups (token_hash, first_name, last_name, mobile, mobile_norm, via, way_in, net_hash, last_sent_at, opened_at)
    select encode(extensions.digest('rb-sw-' || x, 'sha256'), 'hex'), 'Rbtest', 'Rbthousand', '02977' || (10000 + x), '02977' || (10000 + x), 'online', 'texts_page', repeat('b', 64), now(), now() from generate_series(1, 3000) x;
  insert into public.report_texts (signup_id, suburb, suburbs, mobile, mobile_e164, status, consent_words, consent_at, checked_at, proven_at, seen_to)
    select x.id, 'Rbvale', array['Rbvale', 'Rbhill'], x.mobile, '+64' || substr(x.mobile_norm, 2), 'checked', 'Rb words', now(), now(), now(), now() - interval '40 minutes' from public.report_signups x where x.last_name = 'Rbthousand';
  -- the morning run comes on a connection of its own: without this it would reuse the plans made above for a table of a few texts
  discard plans;
  t0 := clock_timestamp(); j := public.report_texts_run();
  out := out || 'a run among 3,000 with texts on: the day''s 200 go, all in the new words, in under 5 seconds: ' || (jsonb_array_length(j->'texts') between 190 and 200
    and (select bool_and(e->>'body' ~ '^(Sale|[0-9]+ sales) published in ' and length(e->>'body') <= 306) from jsonb_array_elements(j->'texts') e) and clock_timestamp() - t0 < interval '5 seconds') || ' (' || round(extract(epoch from clock_timestamp() - t0)::numeric, 2) || 's);';

  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' or out is null then 'PROBLEMS: ' || coalesce((select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g'))::text, 'a check gave no answer') else 'all checks passed' end || E'\n' || coalesce(out, '');
  raise exception 'ROLLBACK %', out;
end $t$;
