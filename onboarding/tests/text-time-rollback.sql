-- Rollback test for migration 131 (readers choose the time of their Saturday Sales Summary). tests/text-time-rollback.js puts 129 and 130 (when they aren't on yet), 131 and
-- its undo inside the block, so one statement applies them, runs the checks and then raises, which undoes it all. A line in CAPITALS means something was wrong.
-- It prints nothing from a real row. Every row it adds is invented (sales in Rdvale, readers on 029 9999 numbers) and undone with the rest. Nothing is texted or emailed.
-- On live, keep away from 8:45am to 5:45pm on a Saturday, from 10:45 to 11:45am, from each quarter hour, and never while a Sales library update is running.
set local statement_timeout = '20s';
do $t$
declare bad text := ''; n_ok int := 0; f0 text; g0 text; c0 text; x text; y text; z text; j jsonb; r record; cl text; n int; td date := (now() at time zone 'Pacific/Auckland')::date; ids uuid[] := '{}'; id1 uuid; lg uuid; tk text;
  mine text[] := array['report_texts_weekly', 'report_text_confirm', 'report_text_first', 'report_public_texts', 'report_texts_state', 'report_texts_reply', 'text_log_result', 'agent_report_signups', 'report_texts_run',
    'report_text_hour', 'report_text_hour_say', 'report_text_hour_list', 'report_text_hour_words', 'report_text_time_send'];
  lk text := 'https://portal.dunnerstunner.co.nz/sales-report/?s=Abcdefgh1234'; sgn text := ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';
begin
  perform set_config('lock_timeout', '3s', true);
  if exists (select 1 from public.sales_runs where status = 'running') then raise exception 'STOPPED: an update is running just now. Try again once it has finished'; end if;
  if md5(pg_get_functiondef('public.report_texts_run()'::regprocedure)) = 'a4dad9c9f8b418ba5c263e2cd119de5d' then execute $mig$__M129__$mig$; end if;
  if to_regprocedure('public.report_texts_weekly(timestamptz)') is null then execute $mig$__M130__$mig$; end if;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into f0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into g0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (mine);
  select md5(string_agg(q.jobname || q.schedule || q.command, '|' order by q.jobname)) into c0 from cron.job q;
  select md5(string_agg(q.jobname || q.schedule || q.command, '|' order by q.jobname)) into y from cron.job q where q.jobname <> 'report-texts-daily';

  -- ═══ piece 1: on, off, and on again: everything as it was, and the times kept ═══
  begin
    execute $mig$__MIGRATION__$mig$;
    select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (mine);
    if x is distinct from g0 then bad := bad || 'ANOTHER FUNCTION CHANGED; '; else n_ok := n_ok + 1; end if;
    select md5(string_agg(q.jobname || q.schedule || q.command, '|' order by q.jobname)) into x from cron.job q where q.jobname <> 'report-texts-daily';
    if x is distinct from y then bad := bad || 'ANOTHER JOB CHANGED; '; else n_ok := n_ok + 1; end if;
    select string_agg(p.oid::regprocedure::text, ', ') into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (mine) and (has_function_privilege('anon', p.oid, 'execute')
       or (p.proname <> 'agent_report_signups' and has_function_privilege('authenticated', p.oid, 'execute')) or (p.proname in ('report_text_time_send', 'report_texts_reply', 'report_texts_run', 'report_public_texts') and not has_function_privilege('service_role', p.oid, 'execute')));
    if x is not null then bad := bad || 'WHO MAY CALL IS WRONG: ' || x || '; '; else n_ok := n_ok + 1; end if;
    begin execute $mig$__MIGRATION__$mig$; bad := bad || 'IT WENT ON TWICE; '; exception when others then if sqlerrm like '%Nothing was changed%' then n_ok := n_ok + 1; else bad := bad || 'TWICE: ' || sqlerrm || '; '; end if; end;
    execute $und$__UNDO__$und$;
    select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
    if x is distinct from f0 then bad := bad || 'THE UNDO LEFT A FUNCTION CHANGED; '; else n_ok := n_ok + 1; end if;
    select md5(string_agg(q.jobname || q.schedule || q.command, '|' order by q.jobname)) into x from cron.job q;
    if x is distinct from c0 then bad := bad || 'THE UNDO LEFT THE JOB CHANGED; '; else n_ok := n_ok + 1; end if;
    execute $mig$__MIGRATION__$mig$; n_ok := n_ok + 1;
    raise exception 'PIECE1';
  exception when others then if sqlerrm <> 'PIECE1' then bad := bad || 'PIECE 1 STOPPED: ' || sqlerrm || '; '; end if;
  end;

  -- ═══ piece 2: the job's times, two years; the words ═══
  begin
    execute $mig$__MIGRATION__$mig$;
    select q.command into cl from cron.job q where q.jobname = 'report-texts-daily';
    cl := split_part(cl, 'from public.report_texts) and ', 2); if cl = '' or position('now()' in cl) = 0 then raise exception 'no condition in the job'; end if;
    n := 0;
    for r in execute 'select extract(isodow from l) = 6 sat, string_agg(to_char(l, ''HH24:MI''), '','' order by l) filter (where ok) at
        from (select t at time zone ''Pacific/Auckland'' l, (' || replace(cl, 'now()', 't') || ') ok from generate_series(timestamptz ''2027-01-01 11:00+00'', ''2028-12-30 10:30+00'', ''30 minutes'') t where extract(hour from t at time zone ''UTC'') in (0, 1, 2, 3, 4, 5, 20, 21, 22, 23)) q
        group by l::date, 1' loop
      n := n + 1;
      if r.at is distinct from (case when r.sat then '09:00,09:30,11:00,11:30,13:00,13:30,15:00,15:30,17:00,17:30' else '11:00' end) then bad := bad || 'A DAY RUNS AT ' || coalesce(r.at, 'no time') || '; '; exit; end if;
    end loop;
    if n <> 729 then bad := bad || 'DAYS LOOKED AT: ' || n || '; '; else n_ok := n_ok + 1; end if;
    if (select q.schedule from cron.job q where q.jobname = 'report-texts-daily') <> '0,30 0-5,20-23 * * *' then bad := bad || 'THE JOB''S TIMES; '; else n_ok := n_ok + 1; end if;
    -- a Saturday has each hour once, and only its own
    select string_agg(h || ':' || (select count(*) from generate_series(timestamptz '2027-07-09 12:00+00', '2027-07-16 11:30+00', '30 minutes') t where public.report_texts_weekly(t, h)), ',' order by h) into x from unnest(array[9, 11, 13, 15, 17]) h;
    if x <> '9:2,11:2,13:2,15:2,17:2' then bad := bad || 'HOURS IN A WEEK: ' || x || '; '; else n_ok := n_ok + 1; end if;
    for r in select * from (values ('9', 9), ('11', 11), ('1', 13), ('3', 15), ('5', 17), (' 5 ', 17), ('5.', 17), ('5pm', 17), ('5 PM', 17), (E'5\n', 17), ('9am', 9), ('11 am!', 11), ('7', null), ('5am', null), ('9pm', null), ('11pm', null), ('13', null), ('1 bedroom?', null), ('9 or 11', null), ('1.30', null),
        ('55', null), ('stop', null), ('stop 5', null), ('5 stop', null), ('', null), (null, null), ('yes', null), ('$5', null), ('-5', null)) v(w, want) loop
      if public.report_text_hour_words(r.w) is distinct from r.want then bad := bad || 'THE REPLY "' || coalesce(r.w, 'null') || '" READ AS ' || coalesce(public.report_text_hour_words(r.w)::text, 'nothing') || '; '; else n_ok := n_ok + 1; end if;
    end loop;
    x := public.report_text_confirm(array['Rdvale'], lk, 11);
    if x <> 'You''re signed up for the Saturday Sales Summary for Rdvale, at about 11am. Another time? Reply 9, 1, 3 or 5. Tap to confirm: ' || lk || sgn then bad := bad || 'THE FIRST TEXT READS: ' || x || '; '; else n_ok := n_ok + 1; end if;
    if public.report_text_confirm(array['Rdvale'], lk, 17) not like '%at about 5pm. Another time? Reply 9, 11, 1 or 3. Tap%' then bad := bad || 'THE FIRST TEXT FOR 5PM; '; else n_ok := n_ok + 1; end if;
    x := public.report_text_confirm(array[repeat('a', 45), repeat('b', 45)], lk, 11);
    if length(x) > 306 or x like '%Another time%' or x not like '%at about 11am. Tap to confirm: ' || lk || sgn then bad := bad || 'THE LONG FIRST TEXT READS: ' || x || '; '; else n_ok := n_ok + 1; end if;
    raise exception 'PIECE2';
  exception when others then if sqlerrm <> 'PIECE2' then bad := bad || 'PIECE 2 STOPPED: ' || sqlerrm || '; '; end if;
  end;

  -- ═══ piece 3: replies, the page, and who is texted when ═══
  begin
    execute $mig$__MIGRATION__$mig$;
    update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id;
    insert into public.text_log (to_norm, body, purpose, status, sent_at) select distinct q.mobile_e164, 'RD', 'report_sold', 'sent', now() from public.report_texts q where q.kind = 'sold' and q.status = 'checked';
    insert into public.market_sales (suburb, address, sold_on, created_at, price, property_type, source, from_comps, past_year_in) values ('Rdvale', '1 Rdtime Street', td - 3, now() - interval '2 days', 500001, 'House', 'reinz', false, false);
    -- 1: on. 2 and 3: one number, two sign-ups, both on. 4: on. 5: waiting. 6: on, stops. Each has had one text of ours (provider rd-n)
    for n in 1 .. 6 loop
      tk := 'Rdtime' || n || repeat('x', 36);
      insert into public.report_signups (first_name, last_name, email, token_hash, via, net_hash, opened_at) values ('Rdtest', 'Rdtime', 'rd-time-' || n || '@example.com', public.report_token_hash(tk), 'online', repeat('d', 64), now()) returning id into id1;
      ids := ids || id1; x := '029 9999 2' || case n when 3 then 2 else n end || '0';
      insert into public.report_texts (signup_id, kind, status, mobile, mobile_e164, suburb, suburbs, consent_words, consent_at, seen_to, checked_at, proven_at) values
        (id1, 'sold', case n when 5 then 'waiting' else 'checked' end, x, public.report_text_e164(x), 'Rdvale', array['Rdvale'], 'RD', now(), now() - interval '8 days', case when n <> 5 then now() - interval '20 days' end, case when n <> 5 then now() end) returning id into id1;
      insert into public.text_log (to_norm, body, purpose, status, sent_at, created_at, provider_id, ref_kind, ref_id) values (public.report_text_e164(x), 'RD', case n when 5 then 'report_first' else 'report_sold' end, 'sent', now() - interval '7 days', now() - interval '7 days', 'rd-' || n, 'report_texts', id1);
    end loop;
    insert into public.text_log (to_norm, body, purpose, status, sent_at, provider_id) values ('+64299999210', 'RD call', 'report_call', 'sent', now(), 'rd-call');
    -- what each reply does. Columns: reply id, from, words, the text it answers; then what comes back, and the number's hour after
    for r in select * from (values
        (1, 'rdr-1', '+64299999210', '5', 'rd-1', 'time', 17), (2, 'rdr-1', '+64299999210', '5', 'rd-1', 'again', 17), (3, 'rdr-2', '+64299999210', '7', 'rd-1', 'tim', 17), (4, 'rdr-3', '+64299999210', '1 bedroom?', 'rd-1', 'tim', 17),
        (5, 'rdr-4', '+64299999210', '9', 'not-ours', 'not ours', 17), (6, 'rdr-5', '+64299999210', '9', null, 'not ours', 17), (7, 'rdr-6', '+64299999210', '9', 'rd-call', 'tim', 17), (8, 'rdr-7', '+64299999240', '9', 'rd-1', 'tim', 17),
        (9, 'rdr-8', '+64299999220', '3pm', 'rd-2', 'time', 15), (10, 'rdr-9', '+64299999250', '1', 'rd-5', 'time', 13), (11, 'rdr-10', '+64299999260', '9', 'rd-6', 'time', 9), (12, 'rdr-11', '+64299999260', 'STOP', 'rd-6', 'stop', 9), (13, 'rdr-12', '+64299999260', '5', 'rd-6', 'tim', 9)) v(k, id, fr, w, msg, says, hr) order by k loop
      j := public.report_texts_reply(r.id, r.fr, r.w, r.msg, null);
      x := case when j->>'ours' = 'false' then 'not ours' when j->>'again' = 'true' then 'again' when j->>'time' = 'true' then 'time' when j->>'stop' = 'true' then 'stop' when j->>'tell_tim' = 'true' then 'tim' else j::text end;
      n := public.report_text_hour(case when r.k = 8 then '+64299999210' else r.fr end);
      if x <> r.says or n <> r.hr then bad := bad || 'REPLY ' || r.k || ' ("' || r.w || '"): ' || x || ', ' || n || '; '; else n_ok := n_ok + 1; end if;
    end loop;
    if (select count(*) from public.report_texts q where q.mobile_e164 = '+64299999220' and q.text_hour = 15) <> 2 or public.report_text_hour('+64299999240') <> 11 then bad := bad || 'THE WRONG SIGN-UPS TOOK THE TIME; '; else n_ok := n_ok + 1; end if;
    -- the text that says so: once on, still waiting, stopped since, and never more than three a day
    for r in select * from (values ('rdr-1', 'Done. Your Saturday Sales Summary will come at about 5pm. To change it, reply 9, 11, 1, 3 or 5.'), ('rdr-9', 'Thanks. Your Saturday Sales Summary will come at about 1pm, once you tap the link in our first text to confirm.'), ('rdr-10', null), ('rdr-2', null)) v(id, want) loop
      select g.id into lg from public.text_log g where g.provider_id = r.id and g.status = 'reply';
      j := public.report_text_time_send(lg);
      if j->>'body' is distinct from r.want || sgn or length(j->>'body') > 306 then bad := bad || 'THE ANSWER TO ' || r.id || ' READS: ' || coalesce(j::text, 'nothing') || '; '; else n_ok := n_ok + 1; end if;
    end loop;
    select g.id into lg from public.text_log g where g.provider_id = 'rdr-1' and g.status = 'reply';
    perform public.report_text_time_send(lg); perform public.report_text_time_send(lg);
    if public.report_text_time_send(lg) is not null or (select count(*) from public.text_log g where g.to_norm = '+64299999210' and g.purpose = 'report_time') <> 3 then bad := bad || 'A FOURTH ANSWER IN A DAY; '; else n_ok := n_ok + 1; end if;
    -- it never moves their sale text's marks, sent or failed
    update public.report_texts set pending_to = now(), last_text_at = null where signup_id = ids[1]; select q.seen_to::text into x from public.report_texts q where q.signup_id = ids[1];
    for r in select g.id, row_number() over (order by g.id) k from public.text_log g where g.to_norm = '+64299999210' and g.purpose = 'report_time' loop perform public.text_log_result(r.id, case when r.k > 1 then 'rd-t' || r.k end, case when r.k = 1 then 'refused' end); end loop;
    if not exists (select 1 from public.report_texts q where q.signup_id = ids[1] and q.pending_to = now() and q.last_text_at is null and q.seen_to::text = x) then bad := bad || 'THE ANSWER MOVED A MARK; '; else n_ok := n_ok + 1; end if;
    update public.report_texts set pending_to = null where signup_id = ids[1];
    j := public.report_texts_reply('rdr-20', '+64299999210', '11', 'rd-t2', null);
    if (j->>'time') is distinct from 'true' or public.report_text_hour('+64299999210') <> 11 then bad := bad || 'A REPLY TO THE ANSWER ITSELF; '; else n_ok := n_ok + 1; end if;
    -- while texts are off or held, or the day's limit is reached: the time is kept and nothing goes
    update public.offer_settings set texts_on = false where id; select g.id into lg from public.text_log g where g.provider_id = 'rdr-8' and g.status = 'reply';
    if public.report_text_time_send(lg) is not null then bad := bad || 'TEXTS ARE OFF AND ONE WENT; '; else n_ok := n_ok + 1; end if;
    update public.offer_settings set texts_on = true, texts_replies_clean_at = now() - interval '3 hours' where id;
    if public.report_text_time_send(lg) is not null then bad := bad || 'TEXTS ARE HELD AND ONE WENT; '; else n_ok := n_ok + 1; end if;
    update public.offer_settings set texts_replies_clean_at = now() where id;
    -- the page: told the time and the choices; picks one; not while off; never an hour we don't offer
    j := public.report_public_texts('Rdtime4' || repeat('x', 36), '203.0.113.9', '{"hour":"17"}');
    if j->>'ok' <> 'true' or j->'texts'->>'hour' <> '17' or j->'texts'->'hours' <> '[9,11,13,15,17]' or jsonb_typeof(j->'send') <> 'null' or public.report_text_hour('+64299999240') <> 17 then bad := bad || 'THE PAGE''S TIME: ' || left(j::text, 200) || '; '; else n_ok := n_ok + 1; end if;
    foreach x in array array['12', '7', '', '9; drop', '017'] loop
      if public.report_public_texts('Rdtime4' || repeat('x', 36), '203.0.113.9', jsonb_build_object('hour', x))->>'ok' <> 'false' or public.report_text_hour('+64299999240') <> 17 then bad := bad || 'THE PAGE TOOK "' || x || '"; '; else n_ok := n_ok + 1; end if;
    end loop;
    if public.report_public_texts('Rdtime5' || repeat('x', 36), '203.0.113.9', '{"hour":"9"}')->>'ok' <> 'false' or public.report_public_texts('Rdtime6' || repeat('x', 36), '203.0.113.9', '{"hour":"9"}')->>'ok' <> 'false' then bad := bad || 'A TIME FOR TEXTS THAT AREN''T ON; '; else n_ok := n_ok + 1; end if;
    -- two sign-ups, one number: the page's newer choice counts for both
    perform public.report_public_texts('Rdtime3' || repeat('x', 36), '203.0.113.9', '{"hour":"9"}');
    if public.report_text_hour('+64299999220') <> 9 or public.report_texts_state(ids[2])->>'hour' <> '9' then bad := bad || 'THE NEWER CHOICE DIDN''T COUNT; '; else n_ok := n_ok + 1; end if;
    -- someone on at another time types this number on their own card: nothing tapped, so its time stays; and their own goes with the old number
    j := public.report_public_texts('Rdtime4' || repeat('x', 36), '203.0.113.9', '{"suburb":"Rdvale","suburbs":["Rdvale"],"mobile":"029 9999 220"}');
    select q.mobile_e164 || ' ' || q.status || ' ' || coalesce(q.text_hour::text, 'none') into x from public.report_texts q where q.signup_id = ids[4] and q.kind = 'sold';
    if x is distinct from '+64299999220 waiting none' or public.report_text_hour('+64299999220') <> 9 then bad := bad || 'A TYPED NUMBER: ' || coalesce(x, 'none') || ', ' || public.report_text_hour('+64299999220') || ' ' || left(j::text, 200) || '; '; else n_ok := n_ok + 1; end if;
    update public.report_texts set text_hour = 17, text_hour_at = clock_timestamp() where signup_id = ids[4];
    if public.report_text_hour('+64299999220') <> 9 then bad := bad || 'A WAITING ROW MOVED A CHECKED NUMBER''S TIME; '; else n_ok := n_ok + 1; end if;
    delete from public.text_log where to_norm = '+64299999220' and purpose = 'report_first';
    update public.report_texts set mobile = '029 9999 240', mobile_e164 = '+64299999240', status = 'checked', checked_at = now(), proven_at = now(), seen_to = now() - interval '8 days' where signup_id = ids[4];
    -- Saturday, hour by hour (the hour is read from a setting here). Chosen: 1 at 11, 2 and 3 at 9, 4 at 5pm
    create or replace function public.report_texts_weekly(p_at timestamptz) returns boolean language sql stable set search_path to 'public' as $q$ select current_setting('t131.hour') <> 'no' $q$;
    create or replace function public.report_texts_weekly(p_at timestamptz, p_hour int) returns boolean language sql stable set search_path to 'public' as $q$ select current_setting('t131.hour') = p_hour::text $q$;
    insert into public.report_signups (first_name, last_name, mobile, mobile_norm, token_hash, via, net_hash, way_in) values ('Rdtest', 'Rdfirst', '029 9999 270', public.crm_norm_value('mobile', '029 9999 270'), encode(sha256('rd-first'::bytea), 'hex'), 'online', repeat('d', 64), 'texts_page') returning id into id1;
    insert into public.report_texts (signup_id, kind, status, mobile, mobile_e164, suburb, suburbs, consent_words, consent_at, text_hour, text_hour_at) values (id1, 'sold', 'waiting', '029 9999 270', '+64299999270', 'Rdvale', array['Rdvale'], 'RD', now(), 15, now());
    delete from public.report_cache where id = 1; y := '';
    foreach x in array array['no', '9', '11', '13', '15', '17', '9', '17'] loop
      perform set_config('t131.hour', x, true); j := public.report_texts_run();
      select string_agg(substr(e->>'to', 10, 2) || case when e->>'purpose' = 'report_first' then 'f' else '' end, '+' order by e->>'to') into z from jsonb_array_elements(j->'texts') e;
      y := y || x || '=' || coalesce(z, '-') || ' ';
      if z like '%f%' and not exists (select 1 from jsonb_array_elements(j->'texts') e where e->>'body' like '%at about 3pm. Another time? Reply 9, 11, 1 or 5. Tap%') then bad := bad || 'THE OWED FIRST TEXT SAYS THE WRONG TIME; '; end if;
    end loop;
    if y <> 'no=27f 9=22 11=21 13=- 15=- 17=24 9=- 17=- ' then bad := bad || 'THE WEEK WENT: ' || y || '; '; else n_ok := n_ok + 1; end if;
    update public.text_log set status = 'failed' where to_norm = '+64299999270';   -- "Not sent", so it is owed again: at 11 only on a Saturday
    update public.text_log set error = 'Not sent: RD' where to_norm = '+64299999270'; perform set_config('t131.hour', '9', true); j := public.report_texts_run(); n := jsonb_array_length(j->'texts');
    perform set_config('t131.hour', '11', true); j := public.report_texts_run();
    if n <> 0 or jsonb_array_length(j->'texts') <> 1 then bad := bad || 'AN OWED FIRST TEXT ON A SATURDAY: ' || n || ' AT 9, ' || jsonb_array_length(j->'texts') || ' AT 11; '; else n_ok := n_ok + 1; end if;
    if exists (select 1 from public.text_log g where g.purpose in ('report_sold', 'report_time') and g.created_at >= now() and g.body not like 'RD%' and g.to_norm not like '+642999992_0') then bad := bad || 'SOMEONE ELSE WAS TEXTED; '; else n_ok := n_ok + 1; end if;
    raise exception 'PIECE3';
  exception when others then if sqlerrm <> 'PIECE3' then bad := bad || 'PIECE 3 STOPPED: ' || sqlerrm || '; '; end if;
  end;

  raise exception 'ROLLBACK 131: % checks passed. %', n_ok, case when bad = '' then 'NONE failed' else 'FAILED: ' || bad end;
end $t$;
