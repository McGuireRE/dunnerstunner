-- Rollback test for migration 071 (the sales report's real names, no mobile on the form, and "Text me when a home sells near me").
-- Run with onboarding/tests/sales-texts-rollback.js, which puts the whole migration inside the block, so one statement applies it,
-- runs the checks and then raises, which undoes it all. Nothing is kept: no table, column, check, function, cron job, secret or row.
-- Lower case reads as expected; CAPITALS or "false" mean something was wrong; the first line counts them.
-- Needs 068 and 069 applied first, with pg_cron, pg_net and 052's app_secrets (on live they are; on the local stand-in:
-- tests/sales-report-standin.sql's chain, then 068, 069, then tests/sales-texts-standin.sql).
-- Written to run as the practice run on LIVE (once Tim says "ready", by the thread, never the builder) as well as on the local stand-in.
-- It only reads what is already there (to show nothing stored changes) and writes invented rows of its own inside the block (names
-- Rbtest-something, emails at example.com, suburbs Rbvale, Rbhill and Rbdale, mobiles 029 9999 97xx, Sales library rows of invented
-- suburbs), all undone by the final raise. It turns the off switch on inside the block only. Nothing is texted and nothing is emailed:
-- the texts and emails are the edge function's, which this block never calls; a text here is only a queued row in the log. It prints
-- counts and true/false only: never a name, number, address, email or figure from a real row. Applying 071 inside it takes the
-- sign-ups table's lock (a column changed) and the settings row's, so on live it is run at a quiet time.
do $t$
declare out text := ''; v_x text; j jsonb; j2 jsonb; ok boolean; v_n int; good text; v_body text; v_code text; v_code2 text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  others_before text; guard_before text; trg_before text; pol_before text; leads_before text; signups_before text; contacts_before text; methods_before text;
  jobs_before text; settings_before text; secrets_before text; hits_before int;
  tka text; tkb text; tkc text; tkd text; tke text; sa uuid; sb uuid; sc uuid; sd uuid; se uuid; la uuid; lb uuid; lc uuid; ca uuid; cb uuid; cc uuid; v_c1 uuid; v_c2 uuid;
  v_r record; v_q record; v_lid uuid;
begin
  -- the signing guard must be exactly the one expected before anything else runs: stop at once if not
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  end if;
  if to_regclass('public.report_signups') is null or to_regprocedure('public.report_lives_in(public.report_signups, jsonb)') is null then
    raise exception 'STOPPED: 068 and 069 are not both applied here, so 071 was not run';
  end if;
  if to_regclass('public.app_secrets') is null or to_regprocedure('cron.schedule(text, text, text)') is null then raise exception 'STOPPED: no app_secrets (052) or pg_cron here, so 071 was not run'; end if;
  -- ── before 071 ──
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('report_public_signup', 'report_public_report', 'agent_report_signups');
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into leads_before from public.leads q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into signups_before from public.report_signups q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into contacts_before from public.crm_contacts q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into methods_before from public.crm_contact_methods q;
  select md5(coalesce(string_agg(jobname || ':' || schedule || ':' || md5(command), ',' order by jobname), '')) into jobs_before from cron.job;
  select md5(coalesce(string_agg((to_jsonb(q))::text, '|'), '')) into settings_before from public.offer_settings q;
  select md5(coalesce(string_agg(name || ':' || md5(value), ',' order by name), '')) into secrets_before from public.app_secrets;
  select count(*) into hits_before from public.offer_hits;

  $mig$__MIGRATION__$mig$;

  -- ── applying 071 changes nothing stored, and no other function, trigger or policy ──
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into v_x from public.leads q;
  out := out || case when v_x = leads_before then 'no lead changed; ' else 'A LEAD CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into v_x from public.report_signups q;
  out := out || case when v_x = signups_before then 'no sign-up changed; ' else 'A SIGN-UP CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into v_x from public.crm_contacts q;
  out := out || case when v_x = contacts_before then 'no person changed; ' else 'A PERSON CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into v_x from public.crm_contact_methods q;
  out := out || case when v_x = methods_before then 'no way to reach anyone changed; ' else 'A CONTACT METHOD CHANGED; ' end;
  select md5(coalesce(string_agg((to_jsonb(q) - 'texts_on')::text, '|'), '')) into v_x from public.offer_settings q;
  out := out || case when v_x = settings_before then 'the settings as they were, ' else 'THE SETTINGS CHANGED, ' end
    || 'with the off switch off: ' || (select not texts_on from public.offer_settings limit 1) || '; ';
  select md5(coalesce(string_agg(name || ':' || md5(value), ',' order by name), '')) into v_x from public.app_secrets where name <> 'report_texts_cron';
  out := out || case when v_x = secrets_before then 'the other secrets unchanged, ' else 'ANOTHER SECRET CHANGED, ' end
    || 'the cron secret made here by the database (64 hex): ' || (select value ~ '^[0-9a-f]{64}$' from public.app_secrets where name = 'report_texts_cron') || '; ';
  select md5(coalesce(string_agg(jobname || ':' || schedule || ':' || md5(command), ',' order by jobname), '')) into v_x from cron.job where jobname not in ('report-texts-daily', 'report-texts-replies');
  out := out || case when v_x = jobs_before then 'the other cron jobs unchanged; ' else 'ANOTHER CRON JOB CHANGED; ' end;
  out := out || 'the two jobs: daily at 21:00 UTC and replies every 15 minutes, to the sales-report door with the secret header read at run time, the secret never in the job: ' || (
    (select count(*) from cron.job where jobname = 'report-texts-daily' and schedule = '0 21 * * *' and command like '%/functions/v1/sales-report%' and command like '%''texts_run''%'
       and command like '%''x-texts-secret'', public.report_texts_secret()%') = 1
    and (select count(*) from cron.job where jobname = 'report-texts-replies' and schedule = '*/15 * * * *' and command like '%''texts_replies''%'
       and command like '%''x-texts-secret'', public.report_texts_secret()%' and command like '%where exists (select 1 from public.text_log where status = ''sent'')%') = 1
    and not exists (select 1 from cron.job j, public.app_secrets a where a.name = 'report_texts_cron' and position(a.value in j.command) > 0)) || '; ';
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into v_x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('report_public_signup', 'report_public_report', 'agent_report_signups', 'report_text_e164', 'report_text_gsm', 'report_text_code', 'report_text_link',
       'report_texts_ask', 'report_text_entries', 'report_text_subs', 'report_text_sold', 'report_text_queue', 'report_text_cap', 'report_texts_state', 'report_text_proven',
       'report_public_texts', 'report_public_text_open', 'report_texts_run', 'report_texts_reply', 'report_texts_reply_told', 'report_texts_secret', 'text_log_queue', 'text_log_result');
  out := out || case when v_x = others_before then 'no other function changed; ' else 'ANOTHER FUNCTION CHANGED; ' end;
  out := out || case when md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before then 'signing guard unchanged; ' else 'THE SIGNING GUARD CHANGED; ' end;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into v_x from pg_trigger
   where not tgisinternal and tgname <> 'touch_report_texts';
  out := out || case when v_x = trg_before then 'every existing trigger unchanged; ' else 'A TRIGGER CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into v_x from pg_policies q where q.tablename not in ('text_log', 'report_texts');
  out := out || case when v_x = pol_before then 'no other policy changed; ' else 'A POLICY CHANGED; ' end;
  out := out || 'the names check and the mobile pair check are not validated (rows there keep what they have): ' || (
    (select count(*) from pg_constraint where conrelid = 'public.report_signups'::regclass and conname in ('report_signups_names_full', 'report_signups_mobile_pair') and not convalidated) = 2) || '; ';
  out := out || 'the mobile may be empty now: ' || ((select count(*) from information_schema.columns where table_schema = 'public' and table_name = 'report_signups'
    and column_name in ('mobile', 'mobile_norm') and is_nullable = 'YES') = 2) || '; ';
  out := out || 'Row Level Security on the two new tables, Tim reads, no one else writes: ' || ((select relrowsecurity from pg_class where oid = 'public.text_log'::regclass)
    and (select relrowsecurity from pg_class where oid = 'public.report_texts'::regclass)
    and (select count(*) from pg_policies where tablename in ('text_log', 'report_texts') and cmd = 'SELECT' and qual like '%is_agent()%') = 2
    and (select count(*) from pg_policies where tablename in ('text_log', 'report_texts')) = 2
    and not has_table_privilege('authenticated', 'public.text_log', 'insert') and not has_table_privilege('authenticated', 'public.report_texts', 'update')
    and not has_table_privilege('anon', 'public.text_log', 'select') and not has_table_privilege('anon', 'public.report_texts', 'select')) || '; ';
  out := out || 'the door''s functions for the service role only; helpers for nobody: ' || (
    has_function_privilege('service_role', 'public.report_public_texts(text, text, jsonb)', 'execute') and not has_function_privilege('authenticated', 'public.report_public_texts(text, text, jsonb)', 'execute')
    and not has_function_privilege('anon', 'public.report_public_texts(text, text, jsonb)', 'execute')
    and has_function_privilege('service_role', 'public.report_public_text_open(text, text)', 'execute') and not has_function_privilege('anon', 'public.report_public_text_open(text, text)', 'execute')
    and not has_function_privilege('authenticated', 'public.report_public_text_open(text, text)', 'execute')
    and has_function_privilege('service_role', 'public.report_texts_run()', 'execute') and not has_function_privilege('authenticated', 'public.report_texts_run()', 'execute')
    and has_function_privilege('service_role', 'public.report_texts_reply(text, text, text)', 'execute') and not has_function_privilege('anon', 'public.report_texts_reply(text, text, text)', 'execute')
    and has_function_privilege('service_role', 'public.report_texts_secret()', 'execute') and not has_function_privilege('authenticated', 'public.report_texts_secret()', 'execute')
    and not has_function_privilege('anon', 'public.report_texts_secret()', 'execute')
    and has_function_privilege('service_role', 'public.text_log_result(uuid, text, text)', 'execute') and not has_function_privilege('authenticated', 'public.text_log_result(uuid, text, text)', 'execute')
    and has_function_privilege('service_role', 'public.text_log_queue(jsonb)', 'execute') and not has_function_privilege('anon', 'public.text_log_queue(jsonb)', 'execute')
    and has_function_privilege('service_role', 'public.report_public_signup(jsonb, text, boolean, text)', 'execute') and not has_function_privilege('anon', 'public.report_public_signup(jsonb, text, boolean, text)', 'execute')
    and has_function_privilege('service_role', 'public.report_public_report(text, text)', 'execute') and not has_function_privilege('authenticated', 'public.report_public_report(text, text)', 'execute')
    and has_function_privilege('authenticated', 'public.agent_report_signups(uuid)', 'execute') and not has_function_privilege('anon', 'public.agent_report_signups(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'public.report_text_proven(uuid)', 'execute') and not has_function_privilege('anon', 'public.report_text_proven(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'public.report_text_queue(uuid, text, text, text, text, timestamptz)', 'execute')
    and not has_function_privilege('authenticated', 'public.report_texts_state(uuid)', 'execute') and not has_function_privilege('anon', 'public.report_text_cap()', 'execute')
    and not has_function_privilege('authenticated', 'public.report_text_e164(text)', 'execute') and not has_function_privilege('authenticated', 'public.report_text_gsm(text)', 'execute')
    and not has_function_privilege('authenticated', 'public.report_text_sold(text, jsonb, text, boolean)', 'execute') and not has_function_privilege('anon', 'public.report_text_code()', 'execute')) || E';\n';

  -- ── the helpers ──
  out := out || 'NZ mobiles only, in E.164: ' || (public.report_text_e164('021 123 4567') = '+64211234567' and public.report_text_e164('+64 27 1234 5678') = '+642712345678'
    and public.report_text_e164('(029) 9999-9701') = '+642999999701' and public.report_text_e164('020 1234 567') = '+64201234567'
    and public.report_text_e164('03 477 1234') is null and public.report_text_e164('+61 412 345 678') is null and public.report_text_e164('021abc4567') is null
    and public.report_text_e164('021 12') is null and public.report_text_e164('') is null and public.report_text_e164(null) is null) || '; ';
  out := out || 'words made plain for one text (macrons, curly quotes and dashes plain, anything outside the basic set out): ' || (
    public.report_text_gsm(E'M\u0101ori Hill \u2014 \u201Crb\u201D {x} \u20AC') = 'Maori Hill - "rb" x' and public.report_text_gsm('12 Rb Street, $1,000') = '12 Rb Street, $1,000') || '; ';
  ok := true;
  for v_n in 1 .. 20 loop v_x := public.report_text_code(); ok := ok and v_x ~ '^[A-Za-z0-9_-]{12}$'; end loop;
  out := out || 'a code is 12 URL-safe characters: ' || (ok and public.report_text_code() <> public.report_text_code()) || '; ';
  j := (select jsonb_agg(jsonb_build_array(gen_random_uuid(), repeat('Rbtest Longname ', 8), 'Rbvale', current_date, 999999999, null, null, null, null, 0)) from generate_series(1, 5));
  v_body := public.report_text_sold('Rbvale', j, public.report_text_link('abcdefghijkl'), false);
  out := out || 'a text of several sales stays within two parts (306 characters) and still names its sender and the way to stop: ' || (length(v_body) <= 306
    and v_body like '5 more sales in Rbvale: %' and v_body like '% and 3 more. Details: https://packages.dunnerstunner.co.nz/sales-report/?s=abcdefghijkl Tim McGuire, McGuire Real Estate. Reply STOP to end.') || '; ';
  j := jsonb_build_array(jsonb_build_array(gen_random_uuid(), '4 Rbsample Lane', 'Rbvale', current_date, 520000, 3, null, null, null, 0),
    jsonb_build_array(gen_random_uuid(), '8 Rbsample Road', 'Rbvale', current_date, 645000, 3, null, null, 12, 0));
  out := out || 'two sales: the plan''s words: ' || (public.report_text_sold('Rbvale', j, 'L', false) = '2 more sales in Rbvale: 4 Rbsample Lane $520,000; 8 Rbsample Road $645,000. Details: L Tim McGuire, McGuire Real Estate. Reply STOP to end.'
    and public.report_text_sold('Rbvale', j - 0, 'L', false) = 'Just sold in Rbvale: 8 Rbsample Road, $645,000, 12 days on the market. Details: L Tim McGuire, McGuire Real Estate. Reply STOP to end.'
    and public.report_text_sold('Rbvale', '[]', 'L', true) = 'No home has sold in Rbvale in the past year. We''ll text you when one does. Details: L Tim McGuire, McGuire Real Estate. Reply STOP to end.') || E';\n';

  -- ── 1. the sign-up form: names in full, the mobile optional ──
  good := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint);
  ok := true;
  for v_x in select unnest(array['J', 'J.', 'T']) loop
    begin perform public.report_public_signup(jsonb_build_object('first_name', v_x, 'last_name', 'Rbtest', 'email', 'rb-tx-short@example.com', 'stamp', good), 'rb-tx-net-0'); ok := false;
    exception when others then ok := ok and sqlerrm = 'Please write your first and last name in full'; end;
  end loop;
  begin perform public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'N.', 'email', 'rb-tx-short@example.com', 'stamp', good), 'rb-tx-net-0'); ok := false;
  exception when others then ok := ok and sqlerrm = 'Please write your first and last name in full'; end;
  begin perform public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbmobile', 'email', 'rb-tx-short@example.com', 'mobile', '12', 'stamp', good), 'rb-tx-net-0'); ok := false;
  exception when others then ok := ok and sqlerrm like 'Please check your mobile number%'; end;
  out := out || 'a one-letter name ("J", "J.", "N.") refused in plain words, and a mobile that is sent still checked: ' || (ok and not exists (select 1 from public.report_signups where email = 'rb-tx-short@example.com')) || '; ';
  begin
    insert into public.report_signups (token_hash, first_name, last_name, email, net_hash, via) values (repeat('a', 64), 'J', 'Rbtest', 'rb-tx-table@example.com', repeat('b', 64), 'online');
    out := out || 'THE TABLE TOOK A ONE-LETTER NAME; ';
  exception when check_violation then out := out || 'the table itself refuses a new one-letter name; ';
  end;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Jo', 'last_name', 'Ng', 'email', 'rb-tx-a@example.com', 'stamp', good, 'via', 'online'), 'rb-tx-net-a');
  tka := j->>'token'; sa := (j->>'id')::uuid;
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', E'O\u2019Neill', 'email', 'rb-tx-b@example.com', 'mobile', '029 9999 9799', 'stamp', good), 'rb-tx-net-b');
  tkb := j2->>'token'; sb := (j2->>'id')::uuid;
  out := out || '"Jo Ng" and O''Neill pass; no mobile is kept empty (both columns), an old page''s mobile as 068 kept it: ' || (j->>'send' = 'true' and j2->>'send' = 'true'
    and (select mobile is null and mobile_norm is null from public.report_signups where id = sa)
    and (select mobile = '029 9999 9799' and mobile_norm = '02999999799' and last_name = 'O''Neill' from public.report_signups where id = sb)) || '; ';
  -- the first open with no mobile: the person and the lead as 068 makes them, no mobile anywhere
  perform public.report_public_report(tka, 'rb-tx-net-a');
  select lead_id, contact_id into la, ca from public.report_signups where id = sa;
  out := out || 'opened with no mobile: a new person and lead, no number on them, no mobile line: ' || (la is not null and ca is not null
    and not exists (select 1 from public.crm_contact_methods where contact_id = ca and kind in ('mobile', 'phone'))
    and (select position('mobile' in coalesce(said, '')) = 0 from public.leads where id = la)) || E';\n';

  -- ── 2. the off switch ──
  j := public.report_public_report(tka, 'rb-tx-net-a');
  out := out || 'off: the card''s state says off, with the card''s words: ' || (j->'texts'->>'on' = 'false' and j->'texts'->>'state' = 'none'
    and j->'texts'->'ask'->>'heading' = 'Know the moment a home sells near you' and j->'texts'->'ask'->>'button' = 'Text me when a home sells'
    and j->'texts'->'ask'->>'words' = 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in that suburb. Reply STOP to end, free.') || '; ';
  j := public.report_public_texts(tka, 'rb-tx-net-a', '{"suburb": "Rbvale", "mobile": "029 9999 9701"}');
  out := out || 'off: the card refuses, nothing kept or queued: ' || (j->>'reason' = 'off' and not exists (select 1 from public.report_texts where signup_id = sa)
    and not exists (select 1 from public.text_log where to_norm = '+642999999701')) || '; ';
  j := public.report_public_texts(tka, 'rb-tx-net-a', '{"call": "true", "mobile": "029 9999 9701"}');
  out := out || 'off: "Ask Tim to call me" keeps the mobile for Tim (not checked), and no text: ' || (j->>'ok' = 'true' and j->>'mobile' = '029 9999 9701' and j->>'checked' = 'false'
    and j->'send' = 'null'::jsonb and (select suburb is null and status = 'waiting' from public.report_texts where signup_id = sa)
    and not exists (select 1 from public.text_log where to_norm = '+642999999701')) || '; ';
  j := public.report_texts_run();
  out := out || 'off: the daily run does nothing: ' || (j->>'on' = 'false' and j->'texts' = '[]'::jsonb) || E';\n';

  -- ── 3. on: the card, the first text and its link ──
  update public.offer_settings set texts_on = true;
  -- invented sales, in the Sales library three hours ago (so a run below counts only the ones it adds later)
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values
    ('Rbvale', (now() at time zone 'Pacific/Auckland')::date - 3, 612000, 'other', '21 Rbexample Street', 24, now() - interval '3 hours'),
    ('Rbvale', (now() at time zone 'Pacific/Auckland')::date - 40, 500000, 'other', '22 Rbexample Street', null, now() - interval '3 hours'),
    ('Rbhill', (now() at time zone 'Pacific/Auckland')::date - 5, 700000, 'other', '1 Rbhill Road', 10, now() - interval '3 hours'),
    ('Rbdale', (now() at time zone 'Pacific/Auckland')::date - 50, 710000, 'other', '2 Rbdale Road', 30, now() - interval '3 hours');
  delete from public.report_cache;
  ok := true;
  begin perform public.report_public_texts(tka, 'rb-tx-net-a', '{"suburb": "Rbnowhere", "mobile": "029 9999 9701"}'); ok := false;
  exception when others then ok := ok and sqlerrm = 'Please choose a suburb from the list'; end;
  begin perform public.report_public_texts(tka, 'rb-tx-net-a', '{"suburb": "Rbvale", "mobile": "03 477 0000"}'); ok := false;
  exception when others then ok := ok and sqlerrm like 'Please check your mobile number (a New Zealand mobile%'; end;
  j := public.report_public_texts('not-a-token', 'rb-tx-net-a', '{"suburb": "Rbvale"}');
  out := out || 'a suburb not in the report, a landline and a link that isn''t live refused: ' || (ok and j->>'reason' = 'closed') || '; ';
  j := public.report_public_texts(tka, 'rb-tx-net-a', '{"suburb": "Rbvale", "mobile": "029 9999 9701"}');
  v_body := j->'send'->>'body'; v_code := substring(v_body from '\?s=([A-Za-z0-9_-]{12}) ');
  select * into v_q from public.report_texts where signup_id = sa;
  out := out || 'asked: waiting, the consent''s exact words and time kept, the first text queued at once with the latest sale: ' || (j->>'ok' = 'true' and j->'texts'->>'state' = 'waiting'
    and v_q.status = 'waiting' and v_q.suburb = 'Rbvale' and v_q.mobile_e164 = '+642999999701' and v_q.consent_at is not null
    and v_q.consent_words = 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in that suburb. Reply STOP to end, free.'
    and j->'send'->>'to' = '+642999999701' and v_body like 'Just sold in Rbvale: 21 Rbexample Street, $612,000, 24 days on the market. Details: https://packages.dunnerstunner.co.nz/sales-report/?s=% Tim McGuire, McGuire Real Estate. Reply STOP to end.'
    and length(v_body) <= 306) || '; ';
  select * into v_r from public.text_log where id = (j->'send'->>'log_id')::uuid;
  out := out || 'the log: queued, the code kept only as its SHA-256, never the code itself: ' || (v_r.status = 'queued' and v_r.purpose = 'report_first' and v_r.ref_kind = 'report_texts'
    and v_r.ref_id = v_q.id and v_r.code_hash = encode(extensions.digest(v_code, 'sha256'), 'hex')
    and not exists (select 1 from public.report_texts x where position(v_code in to_jsonb(x)::text) > 0)) || '; ';
  perform public.text_log_result(v_r.id, 'rb-mm-1', null);
  out := out || 'sent: the log marked with the provider''s id, the request''s last text noted: ' || ((select status = 'sent' and provider_id = 'rb-mm-1' and sent_at is not null from public.text_log where id = v_r.id)
    and (select last_text_at is not null from public.report_texts where id = v_q.id)) || '; ';
  -- a change of suburb (the third request today: the call above, the ask, this one), then a fourth
  j2 := public.report_public_texts(tka, 'rb-tx-net-a', '{"suburb": "Rbhill"}');
  out := out || 'a change of suburb alone: kept, no new text: ' || (j2->>'ok' = 'true' and j2->'send' = 'null'::jsonb
    and (select suburb = 'Rbhill' and status = 'waiting' from public.report_texts where id = v_q.id)
    and (select count(*) from public.text_log where ref_id = v_q.id) = 1) || '; ';
  j := public.report_public_texts(tka, 'rb-tx-net-a', '{"suburb": "Rbvale"}');
  out := out || 'three requests a sign-up a day: the fourth refused: ' || (j->>'reason' = 'too_many_texts') || '; ';
  -- a code that isn't live, and the right one
  j := public.report_public_text_open('AAAAAAAAAAAA', 'rb-tx-net-c');
  j2 := public.report_public_text_open('not a code', 'rb-tx-net-c');
  out := out || 'a code that isn''t live, or isn''t a code: closed: ' || (j->>'reason' = 'closed' and j2->>'reason' = 'closed') || '; ';
  j := public.report_public_text_open(v_code, 'rb-tx-net-c');
  select * into v_q from public.report_texts where id = v_q.id;
  out := out || 'the code opens their report (their own link) and checks the number: ' || (j->>'ok' = 'true' and j->>'token' = tka and v_q.status = 'checked' and v_q.checked_at is not null
    and v_q.proven_at is not null) || '; ';
  out := out || 'checked: the proven mobile on the sign-up and on the NEW person this sign-up made: ' || ((select mobile = '029 9999 9701' and mobile_norm = '02999999701' from public.report_signups where id = sa)
    and exists (select 1 from public.crm_contact_methods where contact_id = ca and kind = 'mobile' and value_norm = '02999999701')) || '; ';
  j := public.report_public_report(tka, 'rb-tx-net-a');
  out := out || 'the card now says on, for its suburb: ' || (j->'texts'->>'state' = 'on' and j->'texts'->>'suburb' = 'Rbhill' and j->'texts'->>'checked' = 'true' and j->'texts'->>'on' = 'true') || '; ';
  -- a code older than 30 days stops working
  update public.text_log set created_at = now() - interval '31 days' where id = v_r.id;
  j := public.report_public_text_open(v_code, 'rb-tx-net-c');
  out := out || 'after 30 days the code is closed: ' || (j->>'reason' = 'closed') || E';\n';

  -- ── 4. the proven mobile never goes onto someone else's record ──
  -- someone already on record with this email (joined by the proven email): a line in the lead's words, nothing on their record
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Known', 'Rbtest Known', 'contact', 'unknown') returning id into v_c1;
  perform public.lead_method(v_c1, 'email', 'rb-tx-c@example.com', null, 'given', null, null);
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Known', 'email', 'rb-tx-c@example.com', 'stamp', good), 'rb-tx-net-d');
  tkc := j->>'token'; sc := (j->>'id')::uuid;
  perform public.report_public_report(tkc, 'rb-tx-net-d');
  select lead_id, contact_id into lc, cc from public.report_signups where id = sc;
  j := public.report_public_texts(tkc, 'rb-tx-net-d', '{"suburb": "Rbvale", "mobile": "029 9999 9703"}');
  v_code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-mm-2', null);
  perform public.report_public_text_open(v_code, 'rb-tx-net-d');
  out := out || 'joined by email: the number is checked, but only a line in the lead''s words, never on their record: ' || (cc = v_c1
    and (select status = 'checked' from public.report_texts where signup_id = sc)
    and not exists (select 1 from public.crm_contact_methods where contact_id = v_c1 and kind in ('mobile', 'phone'))
    and (select said like '%Gave and checked the mobile 029 9999 9703 by text.%' from public.leads where id = lc)
    and (select mobile = '029 9999 9703' from public.report_signups where id = sc)) || '; ';
  -- a new person whose proven number someone else on record has: the number on the new person, and the "Same person?" question (061)
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Other', 'Rbtest Other', 'contact', 'unknown') returning id into v_c2;
  perform public.lead_method(v_c2, 'phone', '029 9999 9704', null, 'given', null, null);
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Newone', 'email', 'rb-tx-d@example.com', 'stamp', good), 'rb-tx-net-e');
  tkd := j->>'token'; sd := (j->>'id')::uuid;
  perform public.report_public_report(tkd, 'rb-tx-net-e');
  select lead_id into v_lid from public.report_signups where id = sd;
  out := out || 'before the check, no question on the new person''s lead: ' || (not exists (select 1 from public.person_links where source = 'lead' and source_id = v_lid and doubt is not null)) || '; ';
  j := public.report_public_texts(tkd, 'rb-tx-net-e', '{"call": "true", "mobile": "029 9999 9704"}');
  v_code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  out := out || '"Ask Tim to call me" with a mobile: one text, "Thanks <first name>. Tim McGuire will call you on this number soon.", with the link: ' || (j->>'checked' = 'false'
    and j->'send'->>'body' like 'Thanks Rbtest. Tim McGuire will call you on this number soon. Your report: https://packages.dunnerstunner.co.nz/sales-report/?s=% Reply STOP to end.'
    and (select suburb is null from public.report_texts where signup_id = sd)) || '; ';
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-mm-3', null);
  j := public.report_public_texts(tkd, 'rb-tx-net-e', '{"call": "true", "mobile": "029 9999 9704"}');
  out := out || 'asked again before it is checked: no second text that day: ' || (j->'send' = 'null'::jsonb and (select count(*) from public.text_log where to_norm = '+642999999704') = 1) || '; ';
  perform public.report_public_text_open(v_code, 'rb-tx-net-e');
  out := out || 'checked from the call text: the number on the new person, and "Same person?" against the record that has it: ' || (
    exists (select 1 from public.crm_contact_methods m join public.report_signups s on s.contact_id = m.contact_id where s.id = sd and m.kind = 'mobile' and m.value_norm = '02999999704')
    and exists (select 1 from public.person_links where source = 'lead' and source_id = v_lid and doubt_contact_id = v_c2 and doubt like 'Same number as Rbtest Other%')
    and not exists (select 1 from public.crm_contact_methods where contact_id = v_c2 and kind = 'email')) || '; ';
  j := public.report_public_texts(tkd, 'rb-tx-net-e', '{"call": "true"}');
  out := out || 'once checked, the call says so for Tim''s email: ' || (j->>'checked' = 'true' and j->>'mobile' = '029 9999 9704' and j->'send' = 'null'::jsonb) || E';\n';

  -- ── 5. the daily run ──
  -- a waiting request over 7 days old becomes unchecked; Tim's rows busy at the check: written by the run
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Waiting', 'email', 'rb-tx-e@example.com', 'stamp', good), 'rb-tx-net-f');
  tke := j->>'token'; se := (j->>'id')::uuid;
  perform public.report_public_report(tke, 'rb-tx-net-f');
  j := public.report_public_texts(tke, 'rb-tx-net-f', '{"suburb": "Rbvale", "mobile": "029 9999 9705"}');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, null, 'Texting is not set up');
  out := out || 'a failed send: the log says why: ' || ((select status = 'failed' and error = 'Texting is not set up' from public.text_log where id = (j->'send'->>'log_id')::uuid)) || '; ';
  j2 := public.report_public_texts(tke, 'rb-tx-net-f', '{"suburb": "Rbvale", "mobile": "029 9999 9705"}');
  j := public.report_public_texts(tke, 'rb-tx-net-f', '{"suburb": "Rbvale", "mobile": "029 9999 9705"}');
  out := out || 'asked again after the first text failed: it goes again; once it has gone, not again: ' || (j2->'send'->>'body' like 'Just sold in Rbvale:%' and j->>'ok' = 'true' and j->'send' = 'null'::jsonb) || '; ';
  perform public.text_log_result((j2->'send'->>'log_id')::uuid, 'rb-mm-4', null);
  update public.report_texts set asked_at = now() - interval '8 days' where signup_id = se;
  update public.report_texts set proven_at = null where signup_id = sc;   -- as if Tim's rows were busy at the check: the run writes it
  -- the checked request on sa (Rbhill): new sales reached the library since its last text
  update public.report_texts set seen_to = now() - interval '2 hours', last_text_at = now() - interval '1 day' where signup_id = sa;
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values
    ('Rbhill', (now() at time zone 'Pacific/Auckland')::date - 1, 640000, 'other', '4 Rbsample Lane', 12, now() - interval '30 minutes'),
    ('Rbhill', (now() at time zone 'Pacific/Auckland')::date - 2, 645000, 'other', '8 Rbsample Road', 9, now() - interval '30 minutes'),
    ('Rbvale', (now() at time zone 'Pacific/Auckland')::date - 2, 655000, 'other', '9 Rbsample Road', 9, now() - interval '30 minutes');
  delete from public.report_cache;
  -- the request on sc (Rbvale, checked): it gets only its suburb's new sale
  update public.report_texts set seen_to = now() - interval '2 hours', last_text_at = now() - interval '1 day' where signup_id = sc;
  j := public.report_texts_run();
  out := out || 'the run: on, the waiting one over 7 days now unchecked: ' || (j->>'on' = 'true' and (select status = 'unchecked' from public.report_texts where signup_id = se)) || '; ';
  out := out || 'a checked number whose writes were busy: written by the run, the line in the lead''s words once only: ' || ((j->>'proven')::int = 1
    and (select proven_at is not null from public.report_texts where signup_id = sc)
    and (select (length(said) - length(replace(said, 'Gave and checked the mobile 029 9999 9703 by text.', ''))) / length('Gave and checked the mobile 029 9999 9703 by text.') = 1 from public.leads where id = lc)) || '; ';
  out := out || 'two new sales in Rbhill since its last text (by when they reached the library): one text, "2 more sales": ' || (
    (select count(*) from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999701') = 1
    and exists (select 1 from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999701' and e->>'body' like '2 more sales in Rbhill: 4 Rbsample Lane $640,000; 8 Rbsample Road $645,000. Details: %')) || '; ';
  out := out || 'one new sale in Rbvale: "Just sold in": ' || (exists (select 1 from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999703'
    and e->>'body' like 'Just sold in Rbvale: 9 Rbsample Road, $655,000, 9 days on the market. Details: %')) || '; ';
  out := out || 'nothing to the unchecked, waiting or call-only ones: ' || (not exists (select 1 from jsonb_array_elements(j->'texts') e where e->>'to' in ('+642999999705', '+642999999704'))) || '; ';
  for v_r in select e from jsonb_array_elements(j->'texts') e loop perform public.text_log_result(((v_r.e)->>'log_id')::uuid, 'rb-mm-run', null); end loop;
  j2 := public.report_texts_run();
  out := out || 'at most one text a request a day: the second run sends nothing: ' || (j2->'texts' = '[]'::jsonb) || '; ';
  out := out || 'sent: its library mark moved on: ' || ((select seen_to > now() - interval '2 hours' and pending_to is null from public.report_texts where signup_id = sa)) || '; ';
  -- the site's cap: 50 texts a day (Tim told once)
  insert into public.text_log (to_norm, body, purpose, status) select '+64290000000', 'rb', 'rb_test', 'queued' from generate_series(1, greatest(0, 50 - (select count(*) from public.text_log
    where created_at > now() - interval '1 day' and status in ('queued', 'sent'))));
  update public.offer_hits set at = at - interval '2 days' where kind = 'report_texts' and net = 'sig:' || se::text;   -- se asked 3 times today above
  update public.report_texts set status = 'checked', checked_at = now() where signup_id = se;
  update public.report_texts set mobile = '029 9999 9706', mobile_e164 = '+642999999706' where signup_id = se;
  j := public.report_public_texts(tke, 'rb-tx-net-f', '{"suburb": "Rbvale", "mobile": "029 9999 9707"}');
  j2 := public.report_public_texts(tke, 'rb-tx-net-f', '{"suburb": "Rbvale", "mobile": "029 9999 9708"}');
  out := out || 'the site''s 50 a day: refused, Tim''s email handed over the first time only: ' || (j->>'reason' = 'busy_texts' and j->>'tell_tim' = 'true' and j2->>'reason' = 'busy_texts'
    and j2->>'tell_tim' = 'false') || '; ';
  delete from public.text_log where purpose = 'rb_test';
  -- their own stop on the card
  j := public.report_public_texts(tkc, 'rb-tx-net-d', '{"stop": "true"}');
  out := out || 'their stop on the card: stopped now, the card says off: ' || (j->'texts'->>'state' = 'stopped' and (select status = 'stopped' and stop_how = 'page' and stopped_at is not null
    from public.report_texts where signup_id = sc)) || E';\n';

  -- ── 6. replies ──
  j := public.report_texts_reply('rb-reply-1', '+642999999701', '  Stop ');
  j2 := public.report_texts_reply('rb-reply-1', '+642999999701', '  Stop ');
  out := out || 'a reply of only stop (any case, spaces trimmed): every request with that number stopped at once, logged once: ' || (j->>'stop' = 'true' and j2->>'again' = 'true'
    and (select status = 'stopped' and stop_how = 'reply' from public.report_texts where signup_id = sa)
    and (select count(*) from public.text_log where status = 'reply' and provider_id = 'rb-reply-1') = 1) || '; ';
  ok := true;
  for v_x in select unnest(array['STOP ALL', 'unsubscribe', 'End', 'cancel', 'QUIT', 'stop.']) loop
    ok := ok and (public.report_texts_reply('rb-reply-w-' || md5(v_x), '+642999999709', v_x)->>'stop') = 'true';
  end loop;
  out := out || 'and its kin (stop all, unsubscribe, end, cancel, quit): ' || ok || '; ';
  update public.offer_settings set texts_on = false;
  j := public.report_texts_reply('rb-reply-2', '+642999999704', 'stop');
  out := out || 'a stop is honoured with the off switch on: ' || (j->>'stop' = 'true' and (select status = 'stopped' from public.report_texts where signup_id = sd)) || '; ';
  update public.offer_settings set texts_on = true;
  j := public.report_texts_reply('rb-reply-3', '+642999999703', 'Please stop texting me after Friday');
  out := out || 'any other reply: Tim told (his email, the number, the words, who has it), nothing stopped: ' || (j->>'stop' = 'false' and j->>'tell_tim' = 'true'
    and j->>'from' = '+642999999703' and j->>'words' = 'Please stop texting me after Friday' and jsonb_array_length(j->'who') = 1) || '; ';
  j2 := public.report_texts_reply('rb-reply-3', '+642999999703', 'Please stop texting me after Friday');
  perform public.report_texts_reply_told((j2->>'log_id')::uuid);
  out := out || 'read again before his email went: told again (his email failed); once told, never again: ' || (j2->>'tell_tim' = 'true' and j2->>'log_id' = j->>'log_id'
    and public.report_texts_reply('rb-reply-3', '+642999999703', 'x')->>'again' = 'true'
    and (select count(*) from public.text_log where status = 'reply' and provider_id = 'rb-reply-3') = 1) || '; ';
  ok := true;
  begin perform public.report_texts_reply('rb reply; drop', '+642999999703', 'x'); ok := false; exception when others then ok := ok and sqlerrm = 'Not a reply id'; end;
  out := out || 'a reply id that isn''t one refused: ' || ok || '; ';
  j := public.report_public_texts(tka, 'rb-tx-net-a', '{"suburb": "Rbvale", "mobile": "029 9999 9701"}');
  out := out || 'after a stop the card can ask again (a fresh yes); the number already checked is on at once (three asks used today here, so refused): ' || (j->>'reason' = 'too_many_texts') || E';\n';

  -- ── 7. Tim's lead page ──
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_report_signups(la);
  out := out || 'the lead''s sign-up carries its texts: the suburb, stopped by reply, the texts newest first (at most 5): ' || (
    j->0->'texts'->>'suburb' = 'Rbhill' and j->0->'texts'->>'status' = 'stopped' and j->0->'texts'->>'stop_how' = 'reply' and j->0->'texts'->>'checked_at' is not null
    and jsonb_array_length(j->0->'texts'->'sent') between 1 and 5 and j->0->'texts'->'sent'->0->>'body' like '2 more sales in Rbhill%'
    and j->0->>'relab_state' is null and j->0 ? 'lives') || '; ';
  ok := true;
  begin perform set_config('request.jwt.claims', '{"email":"rb-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}', true);
    perform public.agent_report_signups(la); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  out := out || 'nobody else reads them: ' || ok || '; ';
  perform set_config('request.jwt.claims', '', true);
  out := out || 'the signing guard still unchanged: ' || (md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before) || ';';

  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' then 'PROBLEMS: ' || (select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g')) else 'all checks passed' end || E'\n' || out;
  raise exception 'ROLLBACK %', out;
end $t$;
