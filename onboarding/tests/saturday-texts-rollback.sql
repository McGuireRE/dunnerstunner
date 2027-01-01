-- Rollback test for migration 130 (the sale texts go once a week, Saturday 11am). tests/saturday-texts-rollback.js puts 129 (when it isn't on yet), 130 and
-- its undo inside the block, so one statement applies them, runs the checks and then raises, which undoes it all. A line in CAPITALS means something was wrong.
-- It only counts what is already there and prints nothing from a real row. Every row it adds is invented (sales in Rcvale, Rchill and Rcbay, readers on
-- 029 9999 numbers) and undone with the rest. No email, and nothing is texted: the database only hands texts to the door, which never sees these.
-- On live, keep away from 9:45 to 11:45am and from each quarter hour, and never while a Sales library update is running: five minutes past one is a good time.
-- "Is it the hour?" is read from a setting inside the test, so Saturday can be tried on any day.
set local statement_timeout = '20s';
do $t$
declare bad text := ''; n_ok int := 0; f0 text; g0 text; c0 text; x text; y text; j jsonb; r record; cl text; b boolean; n int; n2 int; td date := (now() at time zone 'Pacific/Auckland')::date; t0 timestamptz; ids uuid[] := '{}'; id1 uuid;
  mine text[] := array['report_text_sales', 'report_text_confirm', 'report_texts_ask', 'report_texts_run', 'report_texts_weekly'];
  lk text := 'https://portal.dunnerstunner.co.nz/sales-report/?s=Abcdefgh1234'; dd text; one text; names text[]; longest int := 0;
begin
  perform set_config('lock_timeout', '3s', true);
  if exists (select 1 from public.sales_runs where status = 'running') then raise exception 'STOPPED: an update is running just now. Try again once it has finished'; end if;
  if md5(pg_get_functiondef('public.report_texts_run()'::regprocedure)) = 'a4dad9c9f8b418ba5c263e2cd119de5d' then execute $mig$__M129__$mig$; end if;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into f0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into g0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (mine);
  select md5(string_agg(q.jobname || q.schedule || q.command, '|' order by q.jobname)) into c0 from cron.job q;
  select md5(string_agg(q.jobname || q.schedule || q.command, '|' order by q.jobname)) into y from cron.job q where q.jobname <> 'report-texts-daily';

  -- ═══ piece 1: on, then off again: everything as it was ═══
  begin
    execute $mig$__MIGRATION__$mig$;
    select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (mine);
    if x is distinct from g0 then bad := bad || 'ANOTHER FUNCTION CHANGED; '; else n_ok := n_ok + 1; end if;
    select md5(string_agg(q.jobname || q.schedule || q.command, '|' order by q.jobname)) into x from cron.job q where q.jobname <> 'report-texts-daily';
    if x is distinct from y or (select count(*) from cron.job where jobname = 'report-texts-daily') <> 1 then bad := bad || 'ANOTHER JOB CHANGED, OR THE TEXTS'' JOB IS NOT THERE ONCE; '; else n_ok := n_ok + 1; end if;
    if has_function_privilege('anon', 'public.report_texts_run()', 'execute') or has_function_privilege('authenticated', 'public.report_texts_run()', 'execute') or not has_function_privilege('service_role', 'public.report_texts_run()', 'execute')
       or has_function_privilege('anon', 'public.report_texts_weekly(timestamptz)', 'execute') or has_function_privilege('authenticated', 'public.report_texts_weekly(timestamptz)', 'execute')
       or has_function_privilege('anon', 'public.report_text_sales(text[],jsonb,text)', 'execute') or has_function_privilege('authenticated', 'public.report_text_sales(text[],jsonb,text)', 'execute') then bad := bad || 'WHO MAY CALL THEM IS WRONG; '; else n_ok := n_ok + 1; end if;
    begin execute $mig$__MIGRATION__$mig$; bad := bad || 'IT WENT ON TWICE; '; exception when others then if sqlerrm like '%Nothing was changed%' then n_ok := n_ok + 1; else bad := bad || 'TWICE: ' || sqlerrm || '; '; end if; end;
    execute $und$__UNDO__$und$;
    select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
    if x is distinct from f0 then bad := bad || 'THE UNDO LEFT A FUNCTION CHANGED; '; else n_ok := n_ok + 1; end if;
    select md5(string_agg(q.jobname || q.schedule || q.command, '|' order by q.jobname)) into x from cron.job q;
    if x is distinct from c0 then bad := bad || 'THE UNDO LEFT THE JOB CHANGED; '; else n_ok := n_ok + 1; end if;
    raise exception 'PIECE1';
  exception when others then if sqlerrm <> 'PIECE1' then bad := bad || 'PIECE 1 STOPPED: ' || sqlerrm || '; '; end if;
  end;

  -- ═══ piece 2: the hour, all year round ═══
  begin
    execute $mig$__MIGRATION__$mig$;
    for r in select * from (values ('2027-01-08 22:00+00', true), ('2027-01-08 21:59:59+00', false), ('2027-01-08 22:59:59+00', true), ('2027-01-08 23:00+00', false), ('2027-01-09 22:00+00', false), ('2027-01-07 22:00+00', false),
        ('2027-07-09 23:00+00', true), ('2027-07-09 22:30+00', false), ('2027-04-02 22:00+00', true), ('2027-04-09 23:00+00', true), ('2027-04-09 22:00+00', false), ('2027-09-24 23:00+00', true), ('2027-10-01 22:00+00', true), ('2027-10-01 23:00+00', false)) v(t, want) loop
      if public.report_texts_weekly(r.t::timestamptz) is distinct from r.want then bad := bad || 'THE HOUR IS WRONG AT ' || r.t || '; '; else n_ok := n_ok + 1; end if;
    end loop;
    -- the job's own times and its own condition, for two years: once a day at 11:00 here, and at 11:30 too on a Saturday
    select q.command, q.schedule into cl, x from cron.job q where q.jobname = 'report-texts-daily';
    if x <> '0,30 22,23 * * *' then bad := bad || 'THE JOB''S TIMES ARE ' || x || '; '; else n_ok := n_ok + 1; end if;
    cl := split_part(cl, 'from public.report_texts) and ', 2); if cl = '' or position('now()' in cl) = 0 then raise exception 'no condition in the job'; end if;
    n := null;
    for r in execute 'select extract(isodow from l) = 6 sat, count(*) filter (where ok) c, string_agg(to_char(l, ''HH24:MI''), '','' order by l) filter (where ok) at
        from (select t at time zone ''Pacific/Auckland'' l, (' || replace(cl, 'now()', 't') || ') ok from generate_series(timestamptz ''2027-01-01 00:00+00'', ''2028-12-30 23:30+00'', ''30 minutes'') t where extract(hour from t at time zone ''UTC'') in (22, 23)) q
        group by l::date, 1' loop
      n := coalesce(n, 0) + 1;
      if r.at is distinct from (case when r.sat then '11:00,11:30' else '11:00' end) then bad := bad || 'A DAY RUNS AT ' || coalesce(r.at, 'no time') || '; '; exit; end if;
    end loop;
    if n is distinct from 730 then bad := bad || 'DAYS LOOKED AT: ' || coalesce(n, 0) || '; '; else n_ok := n_ok + 1; end if;
    raise exception 'PIECE2';
  exception when others then if sqlerrm <> 'PIECE2' then bad := bad || 'PIECE 2 STOPPED: ' || sqlerrm || '; '; end if;
  end;

  -- ═══ piece 3: the words, quiet week to very busy. A sale here is [id, address, suburb, date sold, price] ═══
  begin
    execute $mig$__MIGRATION__$mig$;
    dd := ', sold ' || to_char(td - 9, 'FMDD FMMonth') || case when extract(year from td - 9) <> extract(year from td) then to_char(td - 9, ' YYYY') else '' end;
    create temp table t130 (n int, chosen text[], sold jsonb, want text) on commit drop;
    insert into t130 values
      (1, array['Rcvale'], '[["","12 Sample Street","Rcvale"]]', 'Saturday Sales Summary. Sale published in Rcvale: 12 Sample Street' || dd || '. See the home and its price: ' || lk),
      (2, array['Rcvale', 'Rchill'], '[["","12 Sample Street","Rcvale"],["","4 Sample Road","Rchill"]]', 'Saturday Sales Summary. 2 sales published: 12 Sample Street, Rcvale' || dd || '; 4 Sample Road, Rchill' || dd || '. See the first one and its price: ' || lk),
      (3, array['Rcvale'], '[["","1 Ash St","Rcvale"],["","2 Ash St","Rcvale"],["","3 Ash St","Rcvale"]]', 'Saturday Sales Summary. 3 sales published in Rcvale: 1 Ash St' || dd || '; 2 Ash St' || dd || '; 3 Ash St' || dd || '. See the first one and its price: ' || lk),
      (4, array['Rcvale'], (select jsonb_agg(jsonb_build_array('', i || ' Sample Street', 'Rcvale')) from generate_series(1, 7) i), 'Saturday Sales Summary. 7 sales published in Rcvale. See the latest one and its price: ' || lk),
      (5, array['Rcbay', 'Rcvale', 'Rchill', 'Rcnone'], (select jsonb_agg(jsonb_build_array('', i || ' Sample Street', case when i <= 5 then 'Rcvale' when i <= 9 then 'Rchill' else 'Rcbay' end)) from generate_series(1, 12) i),
        'Saturday Sales Summary. 12 sales published: Rcvale 5, Rchill 4 and Rcbay 3. See the latest one and its price: ' || lk);
    for r in select * from t130 order by n loop
      select jsonb_agg(e || jsonb_build_array(to_char(td - 9, 'YYYY-MM-DD'), 987654)) into j from jsonb_array_elements(r.sold) e;
      one := public.report_text_sales(r.chosen, j, lk);
      if one is distinct from r.want || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.' then bad := bad || 'WORDS ' || r.n || ' READ: ' || one || '; '; else n_ok := n_ok + 1; end if;
    end loop;
    -- a suburb and a group it is in, both chosen: each sale once (only when a group is on record)
    select g into j from jsonb_array_elements(public.report_groups()) g where jsonb_array_length(g->'suburbs') > 1 limit 1;
    if j is not null then
      x := j->'suburbs'->>0;
      one := public.report_text_sales(array[j->>'name', x], (select jsonb_agg(jsonb_build_array('', i || ' A Very Long Sample Street Name', case when i <= 6 then x else j->'suburbs'->>1 end, to_char(td, 'YYYY-MM-DD'), 1)) from generate_series(1, 8) i), lk);
      if x <> j->>'name' and one not like 'Saturday Sales Summary. 8 sales published: ' || public.report_text_gsm(x) || ' 6 and ' || public.report_text_gsm(j->>'name') || ' 2.%' then bad := bad || 'A GROUP AND ITS SUBURB READ: ' || one || '; '; else n_ok := n_ok + 1; end if;
    end if;
    -- a great many suburbs with long names, every size of week: never longer than two texts, never a price, and the counts always add up
    names := array(select 'Rc ' || repeat(chr(97 + i % 26), 3 + (i * 7) % 24) || ' Bay ' || i from generate_series(1, 40) i);
    longest := 0;
    foreach n in array array[1, 2, 3, 4, 5, 8, 9, 15, 40, 100, 400] loop
      foreach n2 in array array[1, 2, 3, 5, 12, 40] loop
        one := public.report_text_sales(names[1:n2], (select jsonb_agg(jsonb_build_array('', i || ' Sample Street With A Very Long Name Indeed', names[1 + (i * i) % n2], to_char(td - 400, 'YYYY-MM-DD'), 987654)) from generate_series(1, n) i), lk);
        longest := greatest(longest, length(one));
        if length(one) > 306 or one ~ '987|\$|just sold' or position(lk in one) = 0 or one not like '% Reply STOP to end.' then bad := bad || 'WORDS FOR ' || n || ' IN ' || n2 || ': ' || one || '; '; end if;
        if one like '% sales published: %' and (select sum((z.m)[1]::int) from regexp_matches(split_part(split_part(one, ' published: ', 2), '. See', 1), '(?:Bay \d+ |and )(\d+)(?=,| and|$| more)', 'g') z(m)) <> n then bad := bad || 'THE COUNTS DON''T ADD UP: ' || one || '; '; end if;
      end loop;
    end loop;
    if bad = '' then n_ok := n_ok + 1; end if;
    one := public.report_text_confirm(array['Rcvale', 'Rchill'], lk);
    if one <> 'You''re signed up for the Saturday Sales Summary for Rcvale and Rchill, at about 11am. Tap to confirm: ' || lk || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.' then bad := bad || 'THE FIRST TEXT READS: ' || one || '; '; else n_ok := n_ok + 1; end if;
    if length(public.report_text_confirm(names, lk)) > 306 or length(public.report_text_confirm(array[repeat('a', 60), repeat('b', 60)], lk)) > 306 or length(public.report_text_confirm(array[repeat('a', 45), repeat('b', 45), 'c'], lk)) > 306 then bad := bad || 'THE FIRST TEXT IS TOO LONG; '; else n_ok := n_ok + 1; end if;
    raise exception 'PIECE3';
  exception when others then if sqlerrm <> 'PIECE3' then bad := bad || 'PIECE 3 STOPPED: ' || sqlerrm || '; '; end if;
  end;

  -- ═══ piece 4: who is texted, and when ═══
  begin
    execute $mig$__MIGRATION__$mig$;
    create or replace function public.report_texts_weekly(p_at timestamptz) returns boolean language sql stable set search_path to 'public' as $q$ select current_setting('t130.open') = 'yes' $q$;
    perform set_config('t130.open', 'no', true);
    update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id;
    -- nobody real is looked at: as if this week's text had gone to them
    insert into public.text_log (to_norm, body, purpose, status, sent_at) select distinct q.mobile_e164, 'RC', 'report_sold', 'sent', now() from public.report_texts q where q.kind = 'sold' and q.status = 'checked';
    insert into public.market_sales (suburb, address, sold_on, created_at, price, property_type, source, from_comps, past_year_in) values
      ('Rcvale', '1 Rcweek Street', td - 3, now() - interval '6 days', 500001, 'House', 'reinz', false, false), ('Rcvale', '2 Rcweek Street', td - 9, now() - interval '3 days', 500002, 'House', 'reinz', false, false),
      ('Rchill', '3 Rcweek Street', td - 4, now() - interval '1 second', 500003, 'House', 'reinz', false, false), ('Rcbay', '4 Rcweek Street', td - 5, now() - interval '2 days', 500004, 'House', 'reinz', false, false),
      ('Rcbay', '5 Rcweek Street', td - 6, now() - interval '20 days', 500005, 'House', 'reinz', false, false), ('Rcvale', '6 Rcweek Street', td - 90, now() - interval '1 day', 500006, 'House', 'reinz', false, false);
    -- 1: two suburbs. 2 and 3: one number, two sign-ups. 4: a suburb with nothing new. 5: stopped. 6: a first text went yesterday (it must not put Saturday's off)
    for n in 1 .. 6 loop
      insert into public.report_signups (first_name, last_name, email, token_hash, via, net_hash) values ('Rctest', 'Rcweek', 'rc-week-' || n || '@example.com', encode(sha256(('rc-week-' || n)::bytea), 'hex'), 'online', repeat('c', 64)) returning id into id1;
      ids := ids || id1; names := case n when 1 then array['Rcvale', 'Rchill'] when 2 then array['Rcvale'] when 3 then array['Rcbay', 'Rcvale'] when 4 then array['Rcnone'] when 5 then array['Rcvale'] else array['Rchill'] end;
      insert into public.report_texts (signup_id, kind, status, mobile, mobile_e164, suburb, suburbs, consent_words, consent_at, seen_to, checked_at, proven_at, last_text_at) values
        (id1, 'sold', 'checked', '029 9999 939' || case n when 3 then 2 else n end, '+64299999939' || case n when 3 then 2 else n end, names[1], names, 'RC', now(), now() - interval '8 days', now() - interval '20 days', now(), case when n = 6 then now() - interval '19 hours' end);
    end loop;
    perform public.text_stop_number('+642999999395', 'reply', 'RC');
    delete from public.report_cache where id = 1;
    j := public.report_texts_run();
    if jsonb_array_length(j->'texts') <> 0 or exists (select 1 from public.report_texts q where q.signup_id = any (ids) and (q.pending_to is not null or q.seen_to > now() - interval '7 days')) then bad := bad || 'NOT THE HOUR, AND A SALE TEXT WENT OR A MARK MOVED; '; else n_ok := n_ok + 1; end if;
    if (j->>'on') is distinct from 'true' then bad := bad || 'THE DAILY RUN SAYS TEXTS ARE OFF; '; else n_ok := n_ok + 1; end if;
    perform set_config('t130.open', 'yes', true);
    j := public.report_texts_run();
    if (select count(*) from jsonb_array_elements(j->'texts')) <> 3 or (select count(distinct e->>'to') from jsonb_array_elements(j->'texts') e) <> 3 then bad := bad || 'TEXTS ON THE SATURDAY: ' || (select coalesce(string_agg(e->>'to', ','), 'none') from jsonb_array_elements(j->'texts') e) || '; '; else n_ok := n_ok + 1; end if;
    for r in select * from (values ('+642999999391', '1,2,3', 'Saturday Sales Summary. 3 sales published:'), ('+642999999392', '1,2,4', 'Saturday Sales Summary. 3 sales published:%Rcvale%Rcbay'), ('+642999999396', '3', 'Saturday Sales Summary. Sale published in Rchill: 3 Rcweek Street')) v(t, homes, says) loop
      select string_agg(split_part(m.address, ' ', 1), ',' order by m.address) into x from public.text_log g join public.market_sales m on m.id = any (g.sale_ids) where g.to_norm = r.t and g.purpose = 'report_sold';
      select e->>'body' into y from jsonb_array_elements(j->'texts') e where e->>'to' = r.t;
      if x is distinct from r.homes or y not like r.says || '%' or y ~ '50000|\$' or length(y) > 306 then bad := bad || right(r.t, 1) || ' GOT ' || coalesce(x, 'none') || ': ' || coalesce(y, 'no text') || '; '; else n_ok := n_ok + 1; end if;
    end loop;
    if (select q.seen_to from public.report_texts q where q.signup_id = ids[4]) < now() - interval '1 hour' then bad := bad || 'NOTHING NEW, AND THE MARK DIDN''T MOVE; '; else n_ok := n_ok + 1; end if;
    -- half past: nobody gets a second; the one the texting company refused, and the one the first run had no time for, go again
    for r in select g.id, g.to_norm from public.text_log g where g.to_norm in ('+642999999391', '+642999999392', '+642999999396') and g.purpose = 'report_sold' loop
      perform public.text_log_result(r.id, case when right(r.to_norm, 1) = '1' then 'rc-1' end, case right(r.to_norm, 1) when '2' then 'MessageMedia said 400' when '6' then 'Not sent: the day''s run ran out of time, so the next run sends it' end);
    end loop;
    update public.text_log set created_at = now() - interval '30 minutes' where to_norm like '+64299999939_';
    j := public.report_texts_run();
    select string_agg(right(e->>'to', 1), ',' order by e->>'to') into x from jsonb_array_elements(j->'texts') e;
    if x is distinct from '2,6' then bad := bad || 'HALF PAST WENT TO ' || coalesce(x, 'none') || '; '; else n_ok := n_ok + 1; end if;
    for r in select g.id from public.text_log g where g.to_norm like '+64299999939_' and g.status = 'queued' loop perform public.text_log_result(r.id, 'rc-' || r.id, null); end loop;
    -- midweek, with sales waiting: one a number a week, whatever the hour says
    update public.text_log set created_at = now() - interval '3 days' where to_norm like '+64299999939_';
    update public.report_texts set seen_to = now() - interval '8 days' where signup_id = any (ids);
    insert into public.market_sales (suburb, address, sold_on, created_at, price, property_type, source, from_comps, past_year_in) values ('Rchill', '9 Rcweek Street', td - 2, now() - interval '2 hours', 500009, 'House', 'reinz', false, false);
    delete from public.report_cache where id = 1;
    j := public.report_texts_run();
    if jsonb_array_length(j->'texts') <> 0 then bad := bad || 'A SECOND TEXT IN THE WEEK; '; else n_ok := n_ok + 1; end if;
    -- the Saturday after: only what is new since, and a busy week reads as counts
    update public.text_log set created_at = now() - interval '7 days', sent_at = sent_at - interval '7 days' where to_norm like '+64299999939_';
    update public.report_texts set seen_to = now() - interval '1 minute' where signup_id = any (ids);   -- one transaction has one now()
    insert into public.market_sales (suburb, address, sold_on, created_at, price, property_type, source, from_comps, past_year_in)
      select case when i <= 6 then 'Rcvale' else 'Rchill' end, (100 + i) || ' Rcbusy Avenue', td - 2 - i, now() - interval '1 second' + i * interval '1 millisecond', 600000 + i, 'House', 'reinz', false, false from generate_series(1, 10) i;
    delete from public.report_cache where id = 1;
    j := public.report_texts_run();
    select e->>'body' into y from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999391';
    if y is null or y not like 'Saturday Sales Summary. 10 sales published: Rcvale 6 and Rchill 4. See the latest one and its price: https://%' then bad := bad || 'THE BUSY WEEK READS: ' || coalesce(y, 'no text') || '; '; else n_ok := n_ok + 1; end if;
    select string_agg(split_part(m.address, ' ', 1), ',' order by m.address) into x from public.text_log g join public.market_sales m on m.id = any (g.sale_ids) where g.to_norm = '+642999999392' and g.status = 'queued';
    if x is distinct from '101,102,103,104,105,106' then bad := bad || 'THE NUMBER WITH TWO SIGN-UPS GOT ' || coalesce(x, 'none') || '; '; else n_ok := n_ok + 1; end if;
    select left(m.address, 3) into x from public.text_log g join public.market_sales m on m.id = g.sale_ids[1] where g.to_norm = '+642999999391' and g.status = 'queued';
    if x is distinct from '101' then bad := bad || 'THE LINK OPENS ' || coalesce(x, 'none') || ', not the latest; '; else n_ok := n_ok + 1; end if;
    -- a first text refused at 11:00 waits for the next day, one that ran out of time doesn't (report_signups here: no email, never opened)
    for n in 7 .. 8 loop
      insert into public.report_signups (first_name, last_name, mobile, mobile_norm, token_hash, via, net_hash, way_in) values ('Rctest', 'Rcfirst', '029 9999 939' || n, public.crm_norm_value('mobile', '029 9999 939' || n), encode(sha256(('rc-week-' || n)::bytea), 'hex'), 'online', repeat('c', 64), 'texts_page') returning id into id1;
      ids := ids || id1;
      insert into public.report_texts (signup_id, kind, status, mobile, mobile_e164, suburb, suburbs, consent_words, consent_at, seen_to) values (id1, 'sold', 'waiting', '029 9999 939' || n, '+64299999939' || n, 'Rcvale', array['Rcvale'], 'RC', now(), now()) returning id into id1;
      insert into public.text_log (to_norm, body, purpose, status, error, ref_kind, ref_id, created_at) values ('+64299999939' || n, 'RC', 'report_first', 'failed', case n when 7 then 'MessageMedia said 400' else 'Not sent: the day''s run ran out of time, so the next run sends it' end, 'report_texts', id1, now() - interval '30 minutes');
    end loop;
    j := public.report_texts_run(); select string_agg(right(e->>'to', 1), ',' order by e->>'to') into x from jsonb_array_elements(j->'texts') e where e->>'purpose' = 'report_first';
    if x is distinct from '8' then bad := bad || 'HALF PAST, FIRST TEXTS WENT TO ' || coalesce(x, 'none') || '; '; else n_ok := n_ok + 1; end if;
    update public.text_log set created_at = now() - interval '24 hours' where to_norm in ('+642999999397', '+642999999398');
    j := public.report_texts_run(); select string_agg(right(e->>'to', 1), ',' order by e->>'to') into x from jsonb_array_elements(j->'texts') e where e->>'purpose' = 'report_first';
    if x is distinct from '7' then bad := bad || 'THE NEXT MORNING, FIRST TEXTS WENT TO ' || coalesce(x, 'none') || '; '; else n_ok := n_ok + 1; end if;
    delete from public.text_log where to_norm in ('+642999999397', '+642999999398'); update public.report_texts set status = 'stopped', stopped_at = now(), stop_how = 'reply' where mobile_e164 in ('+642999999397', '+642999999398');
    -- the day's limit: nothing goes, no mark moves, and those left are first the next time
    update public.text_log set status = 'failed' where to_norm like '+64299999939_' and status = 'queued';
    update public.report_texts set pending_to = null where signup_id = any (ids);
    insert into public.text_log (to_norm, body, purpose, status, sent_at) select '+6429999940' || lpad(i::text, 2, '0'), 'RC', 'report_first', 'sent', now() from generate_series(1, greatest(0, public.report_texts_limit() - public.report_texts_used(interval '23 hours 30 minutes') - 1)) i;
    update public.report_texts set last_text_at = now() - interval '7 days' where signup_id = any (ids); update public.report_texts set last_text_at = now() - interval '14 days' where signup_id = ids[6];
    j := public.report_texts_run();
    select string_agg(right(e->>'to', 1), ',') into x from jsonb_array_elements(j->'texts') e;
    if x is distinct from '6' or j->'tell_tim' is null then bad := bad || 'AT THE LIMIT IT WENT TO ' || coalesce(x, 'none') || '; '; else n_ok := n_ok + 1; end if;
    if exists (select 1 from public.report_texts q where q.signup_id = any (ids[1:2]) and q.pending_to is not null) then bad := bad || 'LEFT OVER AT THE LIMIT, AND THE MARK MOVED; '; else n_ok := n_ok + 1; end if;
    if exists (select 1 from public.text_log g where g.purpose = 'report_sold' and g.created_at >= now() and g.body <> 'RC' and g.to_norm not like '+64299999939_') then bad := bad || 'SOMEONE ELSE WAS TEXTED A SALE; '; else n_ok := n_ok + 1; end if;
    raise exception 'PIECE4';
  exception when others then if sqlerrm <> 'PIECE4' then bad := bad || 'PIECE 4 STOPPED: ' || sqlerrm || '; '; end if;
  end;

  raise exception 'ROLLBACK 130: % checks passed, longest text %. %', n_ok, longest, case when bad = '' then 'NONE failed' else 'FAILED: ' || bad end;
end $t$;
