-- Rollback test for migration 078 (tests/text-signup-rollback.js puts the migration inside the block). One statement applies it, runs the
-- checks and then raises, which undoes it all: nothing is kept. Lower case reads as expected; CAPITALS or "false" mean something was
-- wrong; the first line counts them. Everything it adds is invented (people named Rbtest, emails at example.com, suburbs Rbvale, Rbhill
-- and Rbdale, mobiles 029 9999 98xx). It turns texting on inside the block only. Nothing is texted or emailed: the database only hands
-- texts to the door, which never sees these. It prints true or false only. It locks the sign-ups' table and the settings row while it
-- runs (a few seconds). On live: run it at a quiet time, away from 10am (when the day's texts go) and from each quarter hour (:00, :15, :30
-- and :45, when the replies are read and a STOP is taken): five minutes past one is a good time. It waits at most 3 seconds for any lock,
-- then stops with everything as it was ("canceling statement due to lock timeout"): run it again a few minutes later.
do $t$
declare out text := ''; j jsonb; j2 jsonb; ok boolean; v text; good text; code text; r record; s public.report_signups; s2 public.report_signups; q public.report_texts; q2 public.report_texts; l public.leads; c public.crm_contacts;
  today date := (now() at time zone 'Pacific/Auckland')::date; n int; t0 timestamptz; sid uuid; cid uuid; cid2 uuid; lid uuid; tk text; snap text; snap2 text; pl text; pl2 public.person_links; mark text; h1 uuid; h2 uuid; h3 uuid; tk2 text; tk3 text;
  nineteen text[] := array['report_public_signup', 'report_public_texts', 'report_signup_join', 'report_public_more', 'report_public_open', 'report_public_report', 'report_text_cap', 'report_text_proven',
    'report_texts_run', 'text_log_result', 'agent_report_relab_tick', 'agent_report_signups', 'agent_report_waiting', 'report_by_token', 'report_public_photos', 'report_public_text_open', 'report_text_sales', 'report_texts_ask', 'report_text_link'];
  helpers text[] := array['report_signup_guard', 'report_names_check', 'report_tag_clean', 'report_text_pick', 'report_texts_limit', 'report_texts_used', 'report_texts_mark', 'report_text_already',
    'report_text_first', 'report_text_first_ok', 'report_call_open', 'report_signup_reach', 'report_email_proven', 'report_text_checked', 'report_signup_wall', 'report_signup_email', 'report_email_token', 'report_texts_shown', 'report_texts_page', 'report_email_ok', 'report_text_page_stopped', 'report_text_stop_mark', 'report_text_last_stop'];
  doors text[] := array['report_public_text_signup', 'report_texts_tell', 'report_public_text_email', 'report_texts_refused', 'report_public_report_kept'];
  tims text[] := array['agent_report_text_start'];
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  link text := 'https://portal.dunnerstunner.co.nz/sales-report/?s='; tail text := ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';
  others_before text; others_after text; meta_before text; meta_after text; trg_before text; trg_after text; pol_before text; pol_after text; signups_before text; signups_after text; rows_before text; rows_after text;
begin
  perform set_config('lock_timeout', '3s', true);   -- first, for this block only: never sit in front of a sign-up, a STOP or Tim
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected, so nothing was run'; end if;
  -- the nineteen it changes must be exactly the bodies 078 was written from: stop at once if not
  if exists (select 1 from (values __MD5S__) x(n, m)
      where (select string_agg(md5(p.prosrc), ',') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = x.n) is distinct from x.m) then
    raise exception 'STOPPED: one of the functions is not the body 078 was written from, so nothing was run'; end if;
  if exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(helpers || doors || tims)) then raise exception 'STOPPED: 078 is here already'; end if;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all(nineteen);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_before
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(nineteen);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg_before from pg_trigger where not tgisinternal;
  select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) into pol_before from pg_policies x;
  select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into signups_before from public.report_signups x;
  select md5(coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.report_texts x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.text_log x), '')
    || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.leads x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.crm_contacts x), '')) into rows_before;

  $mig$__MIGRATION__$mig$;

  -- ── what it changes, and what it leaves ──
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all(nineteen || helpers || doors || tims);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_after
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(nineteen) and p.oid::regprocedure::text <> 'report_text_cap(interval)';
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg_after from pg_trigger where not tgisinternal;
  select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) into pol_after from pg_policies x;
  select md5(coalesce(string_agg((to_jsonb(x) - array['way_in', 'email_ask', 'email_token_hash', 'email_asked_at', 'email_proven_at'])::text, '|' order by x.id), '')) into signups_after from public.report_signups x;
  select md5(coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.report_texts x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.text_log x), '')
    || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.leads x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.crm_contacts x), '')) into rows_after;
  out := out || 'no other function changed: ' || (others_before = others_after) || '; the same nineteen, with their owner, grants and security: ' || (meta_before = meta_after)
    || '; no trigger or policy changed: ' || (trg_before = trg_after and pol_before = pol_after) || '; every sign-up as it was, each marked as come by the report: ' || (signups_before = signups_after
      and not exists (select 1 from public.report_signups where way_in <> 'report')) || '; requests, texts, leads and people untouched: ' || (rows_before = rows_after) || '; ';
  out := out || 'the five for the door are the service role''s only, the one for Tim''s screen signed-in only, the helpers nobody''s: ' || (
    (select count(*) = 5 and bool_and(has_function_privilege('service_role', p.oid, 'execute')) and not bool_or(has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute'))
       from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(doors))
    and has_function_privilege('authenticated', 'public.agent_report_text_start(uuid,text)', 'execute') and not has_function_privilege('anon', 'public.agent_report_text_start(uuid,text)', 'execute')
    and (select count(*) = cardinality(helpers) + 1 and not bool_or(has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('service_role', p.oid, 'execute'))
       from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname = any(helpers) or p.oid = 'public.report_text_cap(interval)'::regprocedure))) || '; ';
  ok := true;
  begin insert into public.report_signups (token_hash, first_name, last_name, mobile, mobile_norm, via, net_hash) values (repeat('a', 64), 'Rbtest', 'Rbnone', '029 9999 9899', '02999999899', 'online', repeat('b', 64)); ok := false; exception when check_violation then null; end;
  begin insert into public.report_signups (token_hash, first_name, last_name, via, way_in, net_hash) values (repeat('a', 64), 'Rbtest', 'Rbnone', 'online', 'texts_page', repeat('b', 64)); ok := false; exception when check_violation then null; end;
  out := out || 'no email only by the new ways in, and only with a mobile: ' || ok || E';\n';

  -- ── room to work in: texting on, nothing counted against the day, three invented suburbs ──
  update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id;
  update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  delete from public.offer_hits where kind like 'report%';
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values
    ('Rbvale', today - 3, 612000, 'other', '21 Rbexample Street', 24, now() - interval '3 hours'), ('Rbhill', today - 5, 700000, 'other', '1 Rbhill Road', 10, now() - interval '3 hours'),
    ('Rbdale', today - 50, 710000, 'other', '2 Rbdale Road', 30, now() - interval '3 hours');
  delete from public.report_cache where id = 1;
  good := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint);
  j := public.report_public_open('rb-su-net-0');
  out := out || 'the public page is told texts are on, and the card''s own words: ' || (j->'texts'->>'on' = 'true' and j->'texts'->'ask' = public.report_texts_ask()) || '; ';

  -- ── a new number ──
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbnew', 'mobile', '+64 29 999 99801', 'suburbs', jsonb_build_array('Rbvale', 'Rbhill', 'Rbvale'), 'stamp', good, 'tag', 'FaceBook', 'email', 'x@example.com', 'mainly', 'selling'), 'rb-su-net-1');
  select * into s from public.report_signups where mobile_norm = '02999999801' and email is null; select * into q from public.report_texts where signup_id = s.id;
  code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  out := out || 'a new number: kept with no email, its way in, tag and suburbs, waiting, with the consent words and time: ' || (s.email is null and s.way_in = 'texts_page' and s.via = 'online' and s.tag = 'facebook' and s.mainly is null
    and s.first_name = 'Rbtest' and s.mobile = '+64 29 999 99801' and s.mobile_norm = public.crm_norm_value('mobile', '029 999 99801') and s.last_sent_at = now() and q.status = 'waiting' and q.kind = 'sold' and q.suburbs = array['Rbvale', 'Rbhill'] and q.suburb = 'Rbvale'
    and q.mobile_e164 = '+642999999801' and q.consent_words = public.report_texts_ask()->>'words' and q.consent_at = now() and q.checked_at is null) || '; ';
  out := out || 'one text, 077''s confirmation word for word, its code kept only scrambled: ' || (j->>'ok' = 'true' and j->>'later' = 'false' and j->'send'->>'to' = '+642999999801'
    and j->'send'->>'body' = 'You''re signed up for home sale texts in Rbvale and Rbhill. Tap to confirm: ' || link || code || tail
    and (select x.purpose = 'report_first' and x.status = 'queued' and x.lands = 'Rbvale' and x.ref_id = q.id and position(code in x.body) = 0 and x.code_hash = encode(extensions.digest(code, 'sha256'), 'hex') from public.text_log x where x.id = (j->'send'->>'log_id')::uuid)
    and not (j ? 'token') and not (j ? 'id')) || '; ';
  out := out || 'no person and no lead before the tap: ' || (s.contact_id is null and s.lead_id is null and s.opened_at is null and not exists (select 1 from public.crm_contacts x where x.display_name = 'Rbtest Rbnew')) || '; ';
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-1', null);
  perform set_config('request.jwt.claims', agent, true);
  out := out || 'it shows in Waiting to open with its way in: ' || coalesce((select e->>'way_in' = 'texts_page' from jsonb_array_elements(public.agent_report_waiting()) e where e->>'id' = s.id::text), false) || '; ';
  perform set_config('request.jwt.claims', '', true);

  -- what can't be taken: plain words, nothing kept
  ok := true;
  for r in select * from (values
      ('{"mobile": "03 477 0000"}'::jsonb, 'Please check your mobile number%'), ('{"mobile": "+61 412 000 000"}', 'Please check your mobile number%'), ('{"mobile": ""}', 'Please check your mobile number%'), ('{"mobile": "021 000"}', 'Please check your mobile number%'),
      ('{"first_name": "R"}', 'Please write your first and last name in full'), ('{"last_name": ""}', 'Please add your first and last name'), ('{"first_name": "www.example.com/1"}', 'Please check your name%'),
      ('{"suburbs": []}', 'Please choose a suburb from the list'), ('{"suburbs": ["Rbnowhere"]}', 'Please choose a suburb from the list'), ('{"suburbs": null}', 'Please choose a suburb from the list')) x(p, m) loop
    begin
      j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbbad', 'mobile', '029 9999 9890', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good) || r.p, 'rb-su-net-2'); ok := false;
    exception when others then ok := ok and sqlerrm like r.m; end;
  end loop;
  out := out || 'a landline, an overseas number, one letter, a web address, no suburb: refused in plain words: ' || (ok and not exists (select 1 from public.report_signups where last_name = 'Rbbad')) || '; ';
  ok := true;
  for r in select * from (values ('{"stamp": ""}'::jsonb, false), (jsonb_build_object('stamp', public.report_stamp((extract(epoch from clock_timestamp()) * 1000)::bigint)), false), ('{}', true)) x(p, sp) loop
    j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbbot', 'mobile', '029 9999 9891', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good) || r.p, 'rb-su-net-3', r.sp);
    ok := ok and j->>'ok' = 'true' and j->>'send' = 'false' and j->>'reason' = 'spam';
  end loop;
  out := out || 'a robot (no stamp, too quick, the hidden field): told nothing, nothing kept: ' || (ok and not exists (select 1 from public.report_signups where last_name = 'Rbbot')) || '; ';
  update public.offer_settings set texts_on = false where id;
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rboff', 'mobile', '029 9999 9892', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-4');
  ok := j->>'ok' = 'false' and j->>'reason' = 'off' and public.report_public_open('rb-su-net-0')->'texts'->>'on' = 'false';
  update public.offer_settings set texts_on = true, texts_replies_clean_at = now() - interval '3 hours' where id;
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rboff', 'mobile', '029 9999 9892', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-4');
  ok := ok and public.report_texts_held() and j->>'reason' = 'off';
  update public.offer_settings set texts_replies_clean_at = now() where id;
  out := out || 'texts off, or held: said so, nothing kept: ' || (ok and not exists (select 1 from public.report_signups where last_name = 'Rboff')) || E';\n';

  -- ── the same number again: the same answer, nothing changed, no second text ──
  select to_jsonb(x)::text into snap from public.report_signups x where x.id = s.id; select to_jsonb(x)::text into snap2 from public.report_texts x where x.id = q.id;
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Other', 'last_name', 'Person', 'mobile', '029 9999 9801', 'suburbs', jsonb_build_array('Rbdale'), 'stamp', good), 'rb-su-net-5');
  out := out || 'still waiting, asked again by anyone: the same answer, no text, nothing changed: ' || (j->>'ok' = 'true' and j->>'later' = 'false' and j->'send' = 'null'::jsonb
    and (select to_jsonb(x)::text from public.report_signups x where x.id = s.id) = snap and (select to_jsonb(x)::text from public.report_texts x where x.id = q.id) = snap2
    and (select count(*) from public.report_signups where mobile_norm = '02999999801') = 1 and not exists (select 1 from public.report_signups where first_name = 'Other')) || '; ';
  ok := false; begin insert into public.report_signups (token_hash, first_name, last_name, mobile, mobile_norm, via, way_in, net_hash) values (repeat('a', 64), 'Rbtest', 'Rbtwice', '029 9999 9801', '02999999801', 'online', 'texts_page', repeat('b', 64)); exception when unique_violation then ok := true; end;
  out := out || 'the table itself allows one sign-up a mobile with no email: ' || ok || '; ';

  -- ── the tap ──
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, created_at) values ('person', 'Rbtest Rbnew', 'Rbtest Rbnew', 'lead', now() - interval '1 year') returning id into cid2;
  insert into public.crm_contact_methods (contact_id, kind, value, value_norm) values (cid2, 'mobile', '029 9999 9801', '02999999801');
  j := public.report_public_text_open(code, 'rb-su-net-1'); tk := j->>'token';
  ok := j->>'ok' = 'true' and j->>'suburb' = 'Rbvale' and j->>'view' = 'on' and j->>'open' = 'false' and j->>'gone' = 'false' and j->'home' = 'null'::jsonb and j->'others' = '[]'::jsonb and j->>'first_name' = 'Rbtest' and j->'texts'->>'state' = 'on' and not j ? 'rows';
  j := public.report_public_report(tk, 'rb-su-net-1');
  select * into s from public.report_signups where id = s.id; select * into l from public.leads where id = s.lead_id; select * into c from public.crm_contacts where id = s.contact_id;
  out := out || 'the tap: number checked, texts on, "Your texts are on" and no report behind it: ' || (ok and j->>'ok' = 'true' and j->>'limited' = 'true' and j->>'first_name' = 'Rbtest' and not j ? 'rows' and j->'texts'->>'state' = 'on' and j->'texts'->'suburbs' = '["Rbvale", "Rbhill"]'::jsonb
    and j->'texts'->>'mobile' = '+64 29 999 99801') || ', with no market update to offer: ' || (j->'more'->>'email' = 'false') || '; ';
  out := out || 'the person and lead made now, its came from still found by every reader, in its own words: ' || (c.relationship = 'lead' and c.lead_source = 'sales_report' and c.marketing_consent = 'unknown' and l.kind = 'buyer' and l.status = 'open' and l.created_by = 'sales report'
    and l.came_from = 'Dunedin sales report, sale texts page (facebook)' and l.said like 'Signed up for home sale texts on % 20__, for Rbvale and Rbhill.') || '; ';
  out := out || 'the checked mobile on them, and no email row: ' || ((select count(*) = 1 and bool_and(m.kind = 'mobile' and m.value_norm = '02999999801') from public.crm_contact_methods m where m.contact_id = c.id)) || '; ';
  out := out || 'a NEW person though the same name and number are on record: asked as Same person, never joined: ' || (c.id <> cid2 and (select x.matched_by = 'new' and x.doubt_contact_id = cid2 and x.doubt like 'Same name and the same number as %' and x.resolved_at is null
    from public.person_links x where x.source = 'lead' and x.source_id = l.id and x.contact_id = c.id)) || '; ';
  out := replace(out, 'a NEW person', 'a new person');
  out := out || 'the first step to call them, tomorrow: ' || ((select count(*) from public.crm_tasks t where t.lead_id = l.id and t.source = 'report_trail:1' and t.title = 'Call Rbtest') = 1) || '; ';
  n := (select count(*) from public.leads where contact_id = c.id);
  j := public.report_public_report(tk, 'rb-su-net-1'); perform public.report_public_text_open(code, 'rb-su-net-1');
  out := out || 'opened again: still one person and one lead: ' || (n = 1 and (select count(*) from public.leads where contact_id = c.id) = 1 and (select contact_id = c.id and lead_id = l.id from public.report_signups where id = s.id)) || '; ';
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_report_signups(l.id);
  out := out || 'the lead page: no email, its way in, the texts: ' || (j->0->>'email' is null and j->0->>'way_in' = 'texts_page' and j->0->'texts'->>'status' = 'checked') || E';\n';

  -- ── "Same person?" yes, then what they add still finds them, by the proven mobile ──
  perform public.agent_person_link_resolve((select id from public.person_links where source = 'lead' and source_id = l.id), true);
  perform set_config('request.jwt.claims', '', true);
  j := public.report_public_more(tk, 'rb-su-net-1', '{"consent": "true", "address": "19 Rbkept Street, Rbvale", "timing": "soon"}');
  select * into s from public.report_signups where id = s.id;
  out := out || 'after Same person, their address goes to the record kept, found by the mobile: ' || (s.contact_id = cid2 and exists (select 1 from public.crm_property_links x where x.contact_id = cid2 and x.role = 'owner' and x.source = 'lead' and x.is_current)) || '; ';
  out := out || 'a market update yes with no email is not taken: ' || (not s.consent and s.consent_at is null and j->'more'->>'consent' = 'false' and (select marketing_consent is distinct from 'opted_in' from public.crm_contacts where id = cid2)) || '; ';
  j := public.report_public_more(tk, 'rb-su-net-1', '{"call": "true"}');
  out := out || 'asked to call: Tim''s email has the mobile and no email: ' || (j->>'call_new' = 'true' and j->'person'->'email' = 'null'::jsonb and j->'person'->>'mobile' = '+64 29 999 99801') || '; ';

  -- 069's tick, after a join: the same rule (and never someone else on the lead)
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbrelab', 'mobile', '029 9999 9802', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good, 'panel', 'true', 'tag', 'bad tag!'), 'rb-su-net-6');
  code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-2', null);
  perform public.report_public_report(public.report_public_text_open(code, 'rb-su-net-6')->>'token', 'rb-su-net-6');
  select * into s from public.report_signups where mobile_norm = '02999999802';
  out := out || 'the panel on the public report says so, a tag it can''t keep left out: ' || (s.way_in = 'texts_panel' and s.tag = '' and (select came_from = 'Dunedin sales report, sale texts panel' from public.leads where id = s.lead_id)) || '; ';
  insert into public.crm_contacts (kind, display_name, relationship) values ('person', 'Rbtest Rbkept', 'lead') returning id into cid;
  update public.person_links set doubt = 'Rb doubt', doubt_contact_id = cid where source = 'lead' and source_id = s.lead_id;
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_person_link_resolve((select id from public.person_links where source = 'lead' and source_id = s.lead_id), true);
  update public.report_signups set relab_state = 'found', relab_finds = '[{"address": "8 Rbtick Road", "suburb": "Rbvale"}]'::jsonb, relab_looked_at = now() where id = s.id;
  j := public.agent_report_relab_tick(s.id, 0);
  out := out || 'a home Tim ticks goes to the record kept too: ' || (j->>'linked' = 'true' and (select contact_id = cid from public.report_signups where id = s.id)) || '; ';
  perform set_config('request.jwt.claims', '', true);
  select * into s2 from public.report_signups where id = s.id;
  out := out || 'the record must hold what they proved: ' || (public.report_signup_reach(s2, cid) and not public.report_signup_reach(s2, cid2)) || E';\n';

  -- ── a number already on ──
  ok := true;
  for r in select x, y from generate_series(1, 6) x, unnest(array[5, 30, 60]) y loop
    ok := ok and length(public.report_text_already((select array_agg(repeat(chr(64 + z), r.y)) from generate_series(1, r.x) z), link || 'abcdefghijkl')) <= 306;
  end loop;
  out := out || 'its words within two parts (306) whatever they chose: ' || ok || '; ';
  update public.text_log set created_at = created_at - interval '2 days' where to_norm in ('+642999999801', '+642999999802');
  select * into q from public.report_texts where signup_id = s.id; update public.report_texts set last_text_at = now() - interval '2 days', seen_to = now() - interval '2 days', pending_to = now() - interval '1 minute' where id = q.id;
  select to_jsonb(x)::text into snap2 from public.report_texts x where x.id = q.id; select to_jsonb(x)::text into snap from public.report_signups x where x.id = s.id; n := (select count(*) from public.report_signups);
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Other', 'last_name', 'Person', 'mobile', '029 9999 9802', 'suburbs', jsonb_build_array('Rbdale', 'Rbhill'), 'stamp', good), 'rb-su-net-7');
  code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  out := out || 'already on: the same answer, one text with their own suburbs and link: ' || (j->>'ok' = 'true' and j->>'later' = 'false'
    and j->'send'->>'body' = 'You''re already getting home sale texts in Rbvale. Change your suburbs here: ' || link || code || tail and (select purpose = 'report_again' from public.text_log where id = (j->'send'->>'log_id')::uuid)) || '; ';
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-3', null);
  out := out || 'nothing of theirs changed, even once it is sent (their next sale text is not put off): ' || ((select to_jsonb(x)::text from public.report_texts x where x.id = q.id) = snap2 and (select to_jsonb(x)::text from public.report_signups x where x.id = s.id) = snap
    and (select count(*) from public.report_signups) = n) || '; ';
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Other', 'last_name', 'Person', 'mobile', '029 9999 9802', 'suburbs', jsonb_build_array('Rbdale'), 'stamp', good), 'rb-su-net-7');
  out := out || 'a second time that day: the same answer, no text: ' || (j->>'ok' = 'true' and j->>'later' = 'false' and j->'send' = 'null'::jsonb) || '; ';
  out := out || 'that link opens their own texts: ' || (public.report_public_text_open(code, 'rb-su-net-6')->>'token' = public.report_token(s.id)) || '; ';
  -- on through the emailed report's own card: the same
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbemail', 'email', 'rb-su-e@example.com', 'stamp', good), 'rb-su-net-8'); sid := (j->>'id')::uuid; tk := j->>'token';
  out := out || 'the emailed sign-up works as it did: ' || (j->>'send' = 'true' and j->>'email' = 'rb-su-e@example.com' and (select way_in = 'report' and email is not null from public.report_signups where id = sid)) || '; ';
  j := public.report_public_report(tk, 'rb-su-net-8'); ok := j->'more'->>'email' = 'true' and (select came_from = 'Dunedin sales report, online' and said like 'Asked for the Dunedin sales report on %' from public.leads where id = (select lead_id from public.report_signups where id = sid));
  j := public.report_public_texts(tk, 'rb-su-net-8', '{"suburbs": ["Rbhill"], "mobile": "029 9999 9803"}'); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-4', null);
  j2 := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbemail', 'mobile', '029 9999 9803', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-9');
  ok := ok and j2->>'ok' = 'true' and j2->'send' = 'null'::jsonb and not exists (select 1 from public.report_signups where mobile_norm = '02999999803' and email is null);
  perform public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-8'); update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999803';
  j2 := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbemail', 'mobile', '029 9999 9803', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-9');
  code := substring(j2->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  out := out || 'a number waiting or on through the emailed report: that report''s own link, no second sign-up: ' || (ok and j2->'send'->>'body' like 'You''re already getting home sale texts in Rbhill.%' and public.report_public_text_open(code, 'rb-su-net-8')->>'token' = tk
    and not exists (select 1 from public.report_signups where mobile_norm = '02999999803' and email is null)) || E';\n';

  -- ── stopped ──
  perform public.text_stop_number('+642999999802', 'reply', 'Replied: STOP');
  update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999802' and status <> 'note'; n := (select count(*) from public.text_log);
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbrelab', 'mobile', '029 9999 9802', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-10');
  perform public.text_stop_number('+642999999810', 'reply', 'Replied: STOP');   -- one that stopped and has no sign-up left
  j2 := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbgone', 'mobile', '029 9999 9810', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-10');
  out := out || 'stopped by a reply, with a sign-up or without: the same answer, no text, nothing kept: ' || (j = '{"ok": true, "later": false, "send": null}'::jsonb and j2 = j and not exists (select 1 from public.report_signups where mobile_norm = '02999999810')
    and (select count(*) from public.text_log where status <> 'note') = n - (select count(*) from public.text_log where status = 'note') + 1 and (select status = 'stopped' from public.report_texts where signup_id = s.id)) || '; ';
  perform public.report_public_texts(tk, 'rb-su-net-8', '{"stop": "true"}'); update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999803';
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbemail', 'mobile', '029 9999 9803', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-11');
  out := out || 'stopped on their report: the same: ' || (j = '{"ok": true, "later": false, "send": null}'::jsonb and not exists (select 1 from public.report_signups where mobile_norm = '02999999803' and email is null)) || '; ';

  -- ── a first text that failed ──
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbfailed', 'mobile', '029 9999 9804', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-12');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, null, 'MessageMedia said 500'); select * into s from public.report_signups where mobile_norm = '02999999804';
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Other', 'last_name', 'Person', 'mobile', '029 9999 9804', 'suburbs', jsonb_build_array('Rbdale'), 'stamp', good), 'rb-su-net-12');
  select * into s2 from public.report_signups where mobile_norm = '02999999804';
  out := out || 'its first text failed: asked again it goes, on the same sign-up with what was first given: ' || (s2.id = s.id and s2.first_name = 'Rbtest' and j->'send'->>'body' like 'You''re signed up for home sale texts in Rbvale. Tap%') || '; ';
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-5', null);

  -- ── cleared after 30 days, never tapped ──
  update public.report_signups set created_at = now() - interval '40 days', last_sent_at = now() - interval '29 days' where id = s.id; perform public.report_signup_guard(repeat('d', 64), null, good, false);
  ok := exists (select 1 from public.report_signups where id = s.id);
  update public.report_signups set last_sent_at = now() - interval '31 days' where id = s.id; perform public.report_signup_guard(repeat('d', 64), null, good, false);
  out := out || 'never tapped: cleared 30 days after its text, not before: ' || (ok and not exists (select 1 from public.report_signups where id = s.id) and not exists (select 1 from public.report_texts where mobile_e164 = '+642999999804')) || '; ';

  -- ── a checked number changed to one another sign-up holds ──
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbmove', 'mobile', '029 9999 9805', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-13');
  tk := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-13')->>'token'; perform public.report_public_report(tk, 'rb-su-net-13');
  update public.report_texts set mobile = '029 9999 9801', mobile_e164 = '+642999999801', checked_at = now(), proven_at = null where signup_id = (select id from public.report_signups where mobile_norm = '02999999805');
  select id into sid from public.report_signups where mobile_norm = '02999999805';
  ok := false; begin ok := public.report_text_proven((select id from public.report_texts where signup_id = sid)); exception when others then ok := false; end;
  out := out || 'a number moved to one another such sign-up holds: no error, both keep their own: ' || (ok and (select mobile_norm = '02999999805' from public.report_signups where id = sid) and (select count(*) = 1 from public.report_signups where mobile_norm = '02999999801' and email is null)) || E';\n';

  -- ── the day's 200 ──
  update public.text_log set created_at = created_at - interval '2 days' where created_at > now() - interval '2 days'; delete from public.offer_hits where kind like 'report%';
  out := out || 'the limit is 200, in one place: ' || (public.report_texts_limit() = 200 and not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosrc ~ 'report_text_cap|text_log' and p.prosrc ~ '< 50\y')) || '; ';
  insert into public.text_log (to_norm, body, purpose, status) select '+642999999000', 'rb', 'rb_test', 'queued' from generate_series(1, 159);
  j := public.report_texts_tell(); insert into public.text_log (to_norm, body, purpose, status) values ('+642999999000', 'rb', 'rb_test', 'queued');
  j2 := public.report_texts_tell();
  out := out || '159: nothing to tell; 160: Tim told once, with the right numbers: ' || (j->>'tell_tim' = 'false' and j2->>'tell_tim' = 'true' and j2->>'tell' = 'warn' and j2->>'limit' = '200' and j2->>'used' = '160' and j2 ? 'tim_email' and public.report_texts_tell()->>'tell_tim' = 'false') || '; ';
  insert into public.text_log (to_norm, body, purpose, status) select '+642999999000', 'rb', 'rb_test', 'queued' from generate_series(1, 39);
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rblast', 'mobile', '029 9999 9806', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-14');
  j2 := public.report_texts_tell();
  out := out || 'the 200th goes, and then Tim is told once: ' || (j->>'later' = 'false' and j->'send'->>'log_id' is not null and j2->>'tell_tim' = 'true' and j2->>'tell' = 'cap' and j2->>'used' = '200' and public.report_texts_tell()->>'tell_tim' = 'false') || '; ';
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-6', null);
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbowed', 'mobile', '029 9999 9807', 'suburbs', jsonb_build_array('Rbhill'), 'stamp', good), 'rb-su-net-15');
  select * into s from public.report_signups where mobile_norm = '02999999807'; select * into q from public.report_texts where signup_id = s.id;
  j2 := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbgone', 'mobile', '029 9999 9810', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-15');
  out := out || 'the 201st: kept, not texted, told it comes in the morning; a stopped number and one waiting are told the same: ' || (j->>'ok' = 'true' and j->>'later' = 'true' and j->'send' = 'null'::jsonb and j->>'tell_tim' = 'false' and s.id is not null and s.last_sent_at is null and q.status = 'waiting'
    and j2 = j and public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rblast', 'mobile', '029 9999 9806', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-15') = j) || '; ';
  delete from public.offer_hits where kind = 'report_text_cap';
  out := out || 'when no text was sent after the 200th, the first refusal tells Tim instead, once: ' || (public.report_text_cap()->>'tell_tim' = 'true' and public.report_text_cap()->>'tell_tim' = 'false') || '; ';
  -- the next morning: yesterday's run a few seconds under 24 hours ago, the rest later than that; one owed for 9 days while texts were held
  update public.text_log set created_at = now() - interval '23 hours 59 minutes' where created_at > now() - interval '1 day' and purpose = 'rb_test';
  update public.report_signups set created_at = now() - interval '9 days' where id = s.id; update public.report_texts set asked_at = now() - interval '9 days', status = 'unchecked' where id = q.id;
  insert into public.report_signups (token_hash, first_name, last_name, mobile, mobile_norm, via, way_in, net_hash) values (repeat('e', 64), 'Rbtest', 'Rbthree', '029 9999 9808', '02999999808', 'online', 'texts_page', repeat('b', 64)) returning id into sid;
  insert into public.report_texts (signup_id, suburb, suburbs, mobile, mobile_e164, status, consent_words, consent_at) values (sid, 'Rbvale', array['Rbvale'], '029 9999 9808', '+642999999808', 'waiting', 'Rb words', now()) returning * into q2;
  insert into public.text_log (to_norm, body, purpose, ref_kind, ref_id, status, error, created_at) select '+642999999808', 'rb', 'report_first', 'report_texts', q2.id, 'failed', 'Rb failure', now() - interval '3 days' from generate_series(1, 3);
  -- someone on, with a sale waiting: they come after
  update public.report_texts set suburb = 'Rbvale', suburbs = array['Rbvale'], status = 'checked', checked_at = now() - interval '3 days', proven_at = now(), stopped_at = null, stop_how = null, seen_to = now() - interval '5 hours', last_text_at = now() - interval '3 days', pending_to = null
   where signup_id = (select id from public.report_signups where mobile_norm = '02999999805' and email is null);
  j := public.report_texts_run();
  select * into s2 from public.report_signups where id = s.id; select * into q from public.report_texts where id = q.id;
  out := out || 'the next morning''s run: the one owed goes first, before the day''s sale texts, marked as a first text: ' || (j->'texts'->0->>'to' = '+642999999807' and j->'texts'->0->>'purpose' = 'report_first' and j->'texts'->0->>'body' like 'You''re signed up for home sale texts in Rbhill. Tap to confirm: %'
    and exists (select 1 from jsonb_array_elements(j->'texts') with ordinality x(e, o) where e->>'to' = '+642999999801' and e->>'body' like '% just sold in Rbvale%' or e->>'body' like 'Just sold in Rbvale%' and not e ? 'purpose')) || '; ';
  out := out || 'its clocks start then (7 days, 30 days): ' || (s2.last_sent_at = now() and q.asked_at = now() and q.status = 'waiting') || '; one that failed three times is not tried again: ' || (not exists (select 1 from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999808')) || '; ';
  perform public.text_log_result((j->'texts'->0->>'log_id')::uuid, null, 'Not sent: the day''s run ran out of time, so the next run sends it');
  j := public.report_texts_run();
  out := out || 'one the run had no time for goes with the next: ' || (j->'texts'->0->>'to' = '+642999999807') || '; ';
  -- the first texts use up the last of the day's: no sale text then, and Tim is told
  perform public.text_log_result((j->'texts'->0->>'log_id')::uuid, null, 'Not sent: rb'); update public.report_texts set seen_to = now() - interval '5 hours', last_text_at = null, pending_to = null where mobile_e164 = '+642999999801' and status = 'checked';
  delete from public.text_log where purpose = 'report_sold' and to_norm like '+6429999998%'; delete from public.offer_hits where kind like 'report_text_%';
  insert into public.text_log (to_norm, body, purpose, status) select '+642999999000', 'rb', 'rb_test', 'queued' from generate_series(1, 199 - public.report_texts_used(interval '23 hours 30 minutes'));
  j := public.report_texts_run();
  out := out || 'with one left it goes to the one owed, the sale texts wait, and Tim is told: ' || (jsonb_array_length(j->'texts') = 1 and j->'texts'->0->>'to' = '+642999999807' and j->>'tell_tim' = 'true' and j->>'limit' = '200') || '; ';
  j := public.report_texts_run();
  out := out || 'none left: nothing goes: ' || (j->'texts' = '[]'::jsonb and j->>'tell_tim' = 'false') || E';\n';

  -- ═══ second part: one home a link, and the wall ═══
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '2 days' where created_at > now() - interval '2 days';
  insert into public.market_sales (suburb, sold_on, price, source, address, bedrooms, days_to_sell, photos, created_at) values ('Rbvale', today - 1, 731731, 'other', '12 Rbwall Street', 3, 24, '[{"path": "sales/rb/w1.jpg", "position": 1}]', now() - interval '1 hour') returning id into h1;
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, photos, created_at) values ('Rbvale', today - 2, 812812, 'other', '3 Rbwall Road', 11, '[{"path": "sales/rb/w2.jpg", "position": 1}]', now() - interval '1 hour') returning id into h2;
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, photos, created_at) values ('Rbvale', today - 3, 913913, 'other', '9 Rbwall Lane', 12, '[{"path": "sales/rb/w3.jpg", "position": 1}]', now() - interval '1 hour') returning id into h3;
  delete from public.report_cache where id = 1; perform public.report_cache_fresh();
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbwall', 'mobile', '029 9999 9840', 'suburbs', jsonb_build_array('Rbvale', 'Rbhill'), 'stamp', good), 'rb-su-net-40');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-w1', null);
  j2 := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-40'); tk := j2->>'token';
  select * into s from public.report_signups where mobile_norm = '02999999840'; select * into q from public.report_texts where signup_id = s.id;
  out := out || 'the first text''s link: "Your texts are on", the person and lead made by the tap itself: ' || (j2->>'view' = 'on' and j2->>'gone' = 'false' and s.lead_id is not null and s.contact_id is not null and s.opened_at is not null and s.open_count = 1
    and j2->'suburbs'->>'Rbvale' = '4' and j2->'look' ? 'contact' and not j2->'look' ? 'review' and j2->'more'->>'off' = 'false') || '; ';
  update public.report_texts set seen_to = now() - interval '2 hours', last_text_at = now() - interval '2 days' where id = q.id;
  j := public.report_texts_run(); select e into j2 from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999840';
  code := substring(j2->>'body' from '\?s=([A-Za-z0-9_-]{12}) '); perform public.text_log_result((j2->>'log_id')::uuid, 'rb-su-w2', null);
  out := out || 'the day''s text for several: the first named, and no price: ' || (j2->>'body' = '3 homes just sold in Rbvale: 12 Rbwall Street; 3 Rbwall Road and 1 more. See the first one and its price: ' || link || code || tail and j2->>'body' !~ '731|812|913|\$') || '; ';
  -- asked directly, with the link their phone keeps
  j := public.report_public_report(tk, 'rb-su-net-40');
  out := out || 'the report asked for directly: no rows, no price, no address: ' || (j->>'ok' = 'true' and j->>'limited' = 'true' and not j ? 'rows' and not j ? 'consent_ask' and j::text !~ '731731|812812|913913|Rbwall (Street|Road|Lane)|sales/rb') || '; ';
  j := public.report_public_photos(tk, 'rb-su-net-40', array[h1, h2, h3, (select id from public.market_sales where address = '21 Rbexample Street')], 'rbvale');
  out := out || 'photos asked for directly: only that text''s first home: ' || (j->'photos' = jsonb_build_object(h1, jsonb_build_array('sales/rb/w1.jpg'))) || '; ';
  j := public.report_public_text_open(code, 'rb-su-net-40');
  out := out || 'the link: one home with its price, the others by address and suburb only: ' || (j->>'view' = 'home' and j->'home'->>0 = h1::text and j->'home'->>1 = '12 Rbwall Street' and j->'home'->>2 = 'Rbvale' and j->'home'->>4 = '731731' and j->'home'->>9 = '1'
    and j->'others' = '[{"address": "3 Rbwall Road", "suburb": "Rbvale"}, {"address": "9 Rbwall Lane", "suburb": "Rbvale"}]'::jsonb and j->>'open' = 'false' and j::text !~ '812812|913913' and position(h2::text in j::text) = 0 and position(h3::text in j::text) = 0 and not j ? 'rows') || '; ';
  out := out || 'opened again, the same home: ' || (public.report_public_text_open(code, 'rb-su-net-40')->'home' = j->'home') || '; ';
  -- another number's text shows them nothing of its home
  update public.text_log set sale_ids = array[h2, h1] where id = (select x.id from public.text_log x where x.to_norm = '+642999999801' and x.ref_kind = 'report_texts' order by x.created_at desc limit 1);
  out := out || 'a home in someone else''s text: no photo: ' || (public.report_public_photos(tk, 'rb-su-net-40', array[h2], '')->'photos' = '{}'::jsonb) || '; ';
  update public.text_log set created_at = now() - interval '31 days' where code_hash = encode(extensions.digest(code, 'sha256'), 'hex');
  out := out || 'after the text''s 30 days: the link closed and its photo too: ' || (public.report_public_text_open(code, 'rb-su-net-40')->>'reason' = 'closed' and public.report_public_photos(tk, 'rb-su-net-40', array[h1], '')->'photos' = '{}'::jsonb) || '; ';
  update public.text_log set created_at = now() where code_hash = encode(extensions.digest(code, 'sha256'), 'hex');
  update public.market_sales set left_out = true where id = h1; delete from public.report_cache where id = 1;
  j := public.report_public_text_open(code, 'rb-su-net-40'); update public.market_sales set left_out = false where id = h1; delete from public.report_cache where id = 1;
  update public.text_log set sale_ids = null where code_hash = encode(extensions.digest(code, 'sha256'), 'hex'); j2 := public.report_public_text_open(code, 'rb-su-net-40');
  update public.text_log set sale_ids = array[h1, h2, h3] where code_hash = encode(extensions.digest(code, 'sha256'), 'hex');
  out := out || 'the home left out since, or an older text with none kept: "Your texts are on", said kindly: ' || (j->>'ok' = 'true' and j->>'view' = 'on' and j->>'gone' = 'true' and j->'home' = 'null'::jsonb and j->'others' = '[]'::jsonb and j2->>'view' = 'on' and j2->>'gone' = 'true') || '; ';
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values ('Rbhill', today - 1, 654654, 'other', '5 Rbwall Place', 12, now() - interval '30 minutes');
  update public.report_texts set seen_to = now() - interval '40 minutes', last_text_at = now() - interval '2 days' where id = q.id; update public.text_log set created_at = created_at - interval '1 day' where to_norm = '+642999999840';
  delete from public.report_cache where id = 1; j := public.report_texts_run(); select e into j2 from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999840';
  out := out || 'one home: ' || (j2->>'body' = 'Just sold in Rbhill: 5 Rbwall Place. See the home and its price: ' || link || substring(j2->>'body' from '\?s=([A-Za-z0-9_-]{12}) ') || tail
    and (select lands = 'Rbhill' from public.text_log where id = (j2->>'log_id')::uuid)) || '; ';
  perform public.text_log_result((j2->>'log_id')::uuid, 'rb-su-w3', null);
  -- a mobile typed behind the wall is not looked at
  n := (select count(*) from public.text_log);
  j := public.report_public_texts(tk, 'rb-su-net-40', '{"call": "true", "mobile": "029 9999 9898"}'); j2 := public.report_public_texts(tk, 'rb-su-net-40', '{"suburbs": ["Rbvale"], "mobile": "029 9999 9898"}');
  out := out || 'behind the wall a mobile typed is not looked at, and nothing is texted: ' || (j->>'mobile' = '029 9999 9840' and j->>'checked' = 'true' and not j ? 'hidden' and j2->>'ok' = 'true' and j2->'texts'->'suburbs' = '["Rbvale"]'::jsonb and j2->'texts'->>'mobile' = '029 9999 9840' and j2->'texts'->>'state' = 'on'
    and n = (select count(*) from public.text_log) and not exists (select 1 from public.report_texts where signup_id = s.id and kind = 'call')) || '; ';
  j := public.report_public_texts(tk, 'rb-su-net-40', '{"stop": "true"}'); j2 := public.report_public_texts(tk, 'rb-su-net-40', '{"suburbs": ["Rbvale", "Rbhill"]}');
  out := out || 'stop, and on again at once: ' || (j->'texts'->>'state' = 'stopped' and j2->'texts'->>'state' = 'on' and j2->'send' = 'null'::jsonb) || E';\n';

  -- ── the email ──
  ok := true;
  foreach v in array array['', 'nope', 'a@b', 'a@example.com;b@example.com', 'a@example.com,b@example.com', 'a b@example.com', repeat('a', 250) || '@example.com'] loop
    begin perform public.report_public_text_email(tk, 'rb-su-net-40', v); ok := false; exception when others then ok := ok and sqlerrm = 'Please check your email address'; end;
  end loop;
  out := out || 'an email that isn''t one is refused in plain words, and a link that isn''t theirs is closed: ' || (ok and public.report_public_text_email(repeat('A', 43), 'rb-su-net-40', 'rb-su-x@example.com')->>'reason' = 'closed'
    and public.report_public_text_email(null, 'rb-su-net-40', 'rb-su-x@example.com')->>'reason' = 'closed') || '; ';
  j := public.report_public_text_email(tk, 'rb-su-net-40', 'rb-su-wrong@example.com'); tk2 := j->>'token';
  j2 := public.report_public_text_email(tk, 'rb-su-net-40', ' RB-su-Right@Example.com '); tk3 := j2->>'token';
  select * into s from public.report_signups where id = s.id;
  out := out || 'asked for: nothing is theirs yet, each email''s link its own, never the phone''s: ' || (j->>'send' = 'true' and j2->>'email' = 'rb-su-right@example.com' and j2->>'first_name' = 'Rbtest' and j2 ? 'contact' and tk2 ~ '^[A-Za-z0-9_-]{43}$' and tk3 ~ '^[A-Za-z0-9_-]{43}$' and tk2 <> tk3 and tk3 <> tk
    and s.email is null and s.email_ask = 'rb-su-right@example.com' and s.email_proven_at is null and s.email_token_hash = public.report_token_hash(tk3)
    and not exists (select 1 from public.crm_contact_methods where value_norm in ('rb-su-right@example.com', 'rb-su-wrong@example.com'))
    and public.report_public_report(tk, 'rb-su-net-40')->>'limited' = 'true') || '; ';
  perform set_config('request.jwt.claims', agent, true); j := public.agent_report_signups(s.lead_id); perform set_config('request.jwt.claims', '', true);
  out := out || 'Tim''s lead page: asked for by email, not opened, the email not shown yet: ' || (j->0->>'email' is null and j->0->>'email_asked_at' is not null and j::text !~ 'rb-su-') || '; ';
  out := out || 'before it is opened its link does nothing else, and the first email''s is closed: ' || (public.report_public_report(tk2, 'rb-su-net-41')->>'reason' = 'closed' and public.report_public_photos(tk3, 'rb-su-net-41', array[h1], '')->>'reason' = 'closed'
    and public.report_public_more(tk3, 'rb-su-net-41', '{"call": "true"}')->>'reason' = 'closed' and public.report_public_texts(tk3, 'rb-su-net-41', '{"stop": "true"}')->>'reason' = 'closed' and public.report_public_text_email(tk3, 'rb-su-net-41', 'rb-su-x@example.com')->>'reason' = 'closed') || '; ';
  perform public.report_public_text_email(tk, 'rb-su-net-40', 'rb-su-right@example.com');   -- the third that day
  j := public.report_public_text_email(tk, 'rb-su-net-40', 'rb-su-right@example.com');
  out := out || 'the same email again is the same link; a fourth ask that day from one sign-up is said plainly: ' || ((select email_token_hash = public.report_token_hash(tk3) from public.report_signups where id = s.id) and j->>'ok' = 'false' and j->>'reason' = 'too_many_emails') || '; ';
  select count(*) into n from public.crm_tasks where lead_id = s.lead_id;
  j := public.report_public_report(tk3, 'rb-su-net-41');
  select * into s2 from public.report_signups where id = s.id; select * into l from public.leads where id = s.lead_id;
  out := out || 'opened: the report, every home: ' || (j->>'ok' = 'true' and not j ? 'limited' and exists (select 1 from jsonb_array_elements(j->'rows') e where e->>0 = h2::text and e->>4 = '812812')
    and j->'more'->>'email' = 'true' and j->'texts'->>'state' = 'on') || '; ';
  out := out || 'on the same sign-up, person and lead, texts still on, no second of anything, no step added: ' || (s2.email = 'rb-su-right@example.com' and s2.email_proven_at is not null and s2.contact_id = s.contact_id and s2.lead_id = s.lead_id and s2.way_in = 'texts_page'
    and (select count(*) = 1 and bool_and(m.got = 'given') from public.crm_contact_methods m where m.contact_id = s.contact_id and m.kind = 'email' and m.value_norm = 'rb-su-right@example.com')
    and (select count(*) from public.leads where contact_id = s.contact_id) = 1 and n = (select count(*) from public.crm_tasks where lead_id = s.lead_id) and l.said like '%: Asked for the full report by email and opened it: rb-su-right@example.com.'
    and exists (select 1 from public.report_texts where signup_id = s.id and status = 'checked') and not exists (select 1 from public.person_links where source = 'lead' and source_id = l.id and doubt is not null)) || '; ';
  out := out || 'the emailed link is never told their mobile, the phone''s own is: ' || (j->'texts'->'mobile' = 'null'::jsonb and j->'texts'->'call_mobile' = 'null'::jsonb and j->'texts'->>'hidden' = 'true' and j::text !~ '9999 ?9840' and public.report_public_report(tk, 'rb-su-net-40')->'texts'->>'mobile' = '029 9999 9840'
    and public.report_public_texts(tk3, 'rb-su-net-41', '{"call": "true"}')->>'hidden' = 'true' and public.report_public_texts(tk3, 'rb-su-net-41', '{"suburbs": ["Rbvale", "Rbhill"]}')::text !~ '9840') || '; ';
  out := out || 'the phone''s link opens the report now too; asked for again there is nothing to send: ' || (jsonb_typeof(public.report_public_report(tk, 'rb-su-net-40')->'rows') = 'array' and public.report_public_text_email(tk, 'rb-su-net-40', 'rb-su-x@example.com') = '{"ok": true, "open": true, "send": false}'::jsonb) || '; ';
  j := public.report_public_text_open(code, 'rb-su-net-40');
  out := out || 'a sale text''s link still opens its one home, told the report is open: ' || (j->>'view' = 'home' and j->>'open' = 'true' and j->>'suburb' = 'Rbvale' and jsonb_array_length(j->'others') = 2 and not j ? 'rows') || '; ';
  j := public.report_public_signup(jsonb_build_object('first_name', 'Someone', 'last_name', 'Else', 'email', 'rb-su-right@example.com', 'stamp', good), 'rb-su-net-42');
  out := out || 'the public form with that email: the same sign-up, its email''s link, never the phone''s: ' || (j->>'send' = 'true' and (j->>'id')::uuid = s.id and j->>'token' = tk3 and (select first_name = 'Rbtest' from public.report_signups where id = s.id)) || '; ';
  j := public.report_public_more(tk3, 'rb-su-net-41', '{"consent": "true", "call": "true"}');
  out := out || 'the market update can be said yes to now, and Tim''s email about a call has both: ' || (j->'more'->>'consent' = 'true' and (select marketing_consent = 'opted_in' from public.crm_contacts where id = s.contact_id) and j->'person'->>'email' = 'rb-su-right@example.com' and j->'person'->>'mobile' = '029 9999 9840' and j->'person'->>'way_in' = 'texts_page') || E';\n';

  -- ── an email that is someone else's already ──
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbholder', 'email', 'rb-su-taken@example.com', 'stamp', good), 'rb-su-net-43'); sid := (j->>'id')::uuid;
  perform public.report_public_report(j->>'token', 'rb-su-net-43'); select contact_id into cid2 from public.report_signups where id = sid;
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbvisit', 'mobile', '029 9999 9841', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-44');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-v1', null); tk := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-44')->>'token';
  select * into s from public.report_signups where mobile_norm = '02999999841'; cid := s.contact_id;
  select to_jsonb(x)::text into snap from public.report_signups x where x.id = sid; select to_jsonb(x)::text into snap2 from public.crm_contacts x where x.id = cid2;
  j := public.report_public_text_email(tk, 'rb-su-net-44', 'rb-su-taken@example.com'); tk3 := j->>'token';
  out := out || 'asked for: the same answer as any email: ' || ((select array_agg(k order by k) from jsonb_object_keys(j) k) = array['contact', 'email', 'first_name', 'id', 'ok', 'send', 'token'] and j->>'first_name' = 'Rbtest' and (j->>'id')::uuid = s.id) || '; ';
  j := public.report_public_report(tk3, 'rb-su-net-45'); select * into s from public.report_signups where id = s.id;
  out := out || 'opened: they get their report, nothing of the other''s is shown or changed, and nothing joins: ' || (jsonb_typeof(j->'rows') = 'array' and j->'texts'->'suburbs' = '["Rbvale"]'::jsonb and j->'more'->>'email' = 'true' and j::text !~ 'Rbholder' and s.email is null and s.email_proven_at is not null and s.contact_id = cid
    and (select to_jsonb(x)::text from public.report_signups x where x.id = sid) = snap and (select to_jsonb(x)::text from public.crm_contacts x where x.id = cid2) = snap2 and (select count(*) = 2 from public.crm_contact_methods where value_norm = 'rb-su-taken@example.com')) || '; ';
  select * into pl2 from public.person_links where source = 'lead' and source_id = s.lead_id;
  out := out || 'Tim is asked "Same person?": ' || (pl2.contact_id = cid and pl2.doubt_contact_id = cid2 and pl2.doubt = 'Same email as Rbtest Rbholder, already on record with a different name. Check whether they are the same person.') || '; ';
  perform set_config('request.jwt.claims', agent, true); perform public.agent_person_link_resolve(pl2.id, true); j := public.agent_report_signups(s.lead_id); perform set_config('request.jwt.claims', '', true);
  j2 := public.report_public_more(tk3, 'rb-su-net-45', '{"consent": "true"}');
  out := out || 'he says yes: what they add goes to the record kept, and his page has the email: ' || (j2->'more'->>'consent' = 'true' and (select contact_id = cid2 from public.report_signups where id = s.id) and (select marketing_consent = 'opted_in' from public.crm_contacts where id = cid2)
    and exists (select 1 from jsonb_array_elements(j) e where e->>'id' = s.id::text and e->>'email' = 'rb-su-taken@example.com' and e->>'email_asked_at' is null)) || '; ';
  -- a question about someone else is already waiting; the same email a third time
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbthird', 'mobile', '029 9999 9842', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-46');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-t1', null); tk := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-46')->>'token';
  select * into s from public.report_signups where mobile_norm = '02999999842';
  update public.person_links set doubt = 'Rb waiting', doubt_contact_id = (select contact_id from public.report_signups where mobile_norm = '02999999840') where source = 'lead' and source_id = s.lead_id;
  perform public.report_public_report(public.report_public_text_email(tk, 'rb-su-net-46', 'rb-su-taken@example.com')->>'token', 'rb-su-net-46');
  out := out || 'a question already waiting about someone else is left, and this one goes in the lead''s notes: ' || ((select doubt = 'Rb waiting' from public.person_links where source = 'lead' and source_id = s.lead_id)
    and (select notes like 'Sales report, %: gave the email rb-su-taken@example.com. Same email as Rbtest Rbholder, already on record with a different name. Check whether%' from public.leads where id = s.lead_id)) || '; ';
  -- the address's own limit, silent; its link's 30 days; a person taken off the lead
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbfourth', 'mobile', '029 9999 9843', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-47');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-f1', null); tk := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-47')->>'token';
  select * into s from public.report_signups where mobile_norm = '02999999843';
  j := public.report_public_text_email(tk, 'rb-su-net-47', 'rb-su-taken@example.com');
  out := out || 'a fourth email in a day to one address, whoever asks: nothing sent, nothing said, nothing kept: ' || (j->>'ok' = 'true' and j->>'send' = 'false' and not j ? 'token' and (select email_ask is null from public.report_signups where id = s.id)) || '; ';
  tk3 := public.report_public_text_email(tk, 'rb-su-net-47', 'rb-su-late@example.com')->>'token'; update public.report_signups set email_asked_at = now() - interval '31 days' where id = s.id;
  ok := public.report_public_report(tk3, 'rb-su-net-47')->>'reason' = 'closed'; perform public.report_signup_guard(repeat('d', 64), null, good, false);
  out := out || 'never opened: closed after 30 days and the email let go, the texts not: ' || (ok and (select email_ask is null and email_token_hash is null and email_asked_at is null from public.report_signups where id = s.id) and exists (select 1 from public.report_texts where signup_id = s.id and status = 'checked')) || '; ';
  delete from public.lead_people where lead_id = s.lead_id; perform public.report_public_report(public.report_public_text_email(tk, 'rb-su-net-47', 'rb-su-late@example.com')->>'token', 'rb-su-net-47');
  out := out || 'taken off the lead by Tim: their report opens, and no one is given the email: ' || (not public.report_signup_wall((select x from public.report_signups x where x.id = s.id)) and not exists (select 1 from public.crm_contact_methods where value_norm = 'rb-su-late@example.com')
    and (select notes like '%opened the full report from the email rb-su-late@example.com, but they are no longer one of the people on this lead%' from public.leads where id = s.lead_id)) || '; ';
  ok := true;
  begin update public.report_signups set email_proven_at = now(), email_ask = null, email_token_hash = null, email_asked_at = null where id = s.id; ok := false; exception when check_violation then null; end;
  begin update public.report_signups set email_ask = 'Not An Email' where id = s.id; ok := false; exception when check_violation then null; end;
  out := out || 'the table keeps the pair together and the email''s shape: ' || ok || E';\n';

  -- ═══ after the independent review ═══
  -- ── still waiting: one more first text, a day apart, 3 in 30 days, with what was first given ──
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '2 days' where created_at > now() - interval '2 days';
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbagain', 'mobile', '029 9999 9850', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-50');
  code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-r1', null);
  select * into s from public.report_signups where mobile_norm = '02999999850'; ok := true; n := 0; v := '';
  for i in 1 .. 4 loop
    -- 23 hours after the last: nothing; 25 hours after: one more, until three have gone in 30 days
    update public.text_log set created_at = created_at - interval '23 hours' where to_norm = '+642999999850';
    j := public.report_public_text_signup(jsonb_build_object('first_name', 'Other', 'last_name', 'Person', 'mobile', '029 9999 9850', 'suburbs', jsonb_build_array('Rbdale'), 'stamp', good), 'rb-su-net-5' || i);
    ok := ok and j = '{"ok": true, "later": false, "send": null}'::jsonb;
    update public.text_log set created_at = created_at - interval '2 hours' where to_norm = '+642999999850'; update public.report_texts set status = 'unchecked', asked_at = now() - interval '8 days' where signup_id = s.id;
    j := public.report_public_text_signup(jsonb_build_object('first_name', 'Other', 'last_name', 'Person', 'mobile', '029 9999 9850', 'suburbs', jsonb_build_array('Rbdale'), 'stamp', good), 'rb-su-net-5' || i);
    ok := ok and j->>'ok' = 'true' and j->>'later' = 'false' and (select array_agg(k order by k) from jsonb_object_keys(j) k) = array['later', 'ok', 'send'];
    if j->'send'->>'log_id' is not null then
      n := n + 1; v := v || i; perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-r' || i, null);
      ok := ok and j->'send'->>'body' like 'You''re signed up for home sale texts in Rbvale. Tap to confirm: %' and j->'send'->>'purpose' = 'report_first' and (select x.status = 'waiting' and x.asked_at = now() from public.report_texts x where x.signup_id = s.id);
    end if;
  end loop;
  out := out || 'still waiting, asked for again: one more a day after the last, three in 30 days and no fourth, the same answer: ' || (ok and n = 2 and v = '12') || '; ';
  update public.text_log set created_at = created_at - interval '26 days' where id = (select x.id from public.text_log x where x.to_norm = '+642999999850' order by x.created_at limit 1);
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Other', 'last_name', 'Person', 'mobile', '029 9999 9850', 'suburbs', jsonb_build_array('Rbdale'), 'stamp', good), 'rb-su-net-55');
  select * into s2 from public.report_signups where mobile_norm = '02999999850'; perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-r9', null);
  out := out || 'the first 30 days old: one more; the name and suburbs first given kept throughout, one sign-up: ' || (j->'send'->>'log_id' is not null and s2.id = s.id and s2.first_name = 'Rbtest' and s2.last_sent_at = now() and (select suburbs = array['Rbvale'] from public.report_texts where signup_id = s.id)
    and not exists (select 1 from public.report_signups where first_name = 'Other')) || '; ';
  j2 := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-55');
  out := out || 'the newest link opens it: ' || (j2->>'ok' = 'true' and j2->'texts'->>'state' = 'on') || '; ';
  -- waiting, then STOP; and the day's 200 used
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbhalt', 'mobile', '029 9999 9851', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-56'); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-h1', null);
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbfull', 'mobile', '029 9999 9852', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-56'); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-h2', null);
  update public.text_log set created_at = created_at - interval '25 hours' where to_norm in ('+642999999851', '+642999999852'); perform public.text_stop_number('+642999999851', 'reply', 'Replied: STOP');
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbhalt', 'mobile', '029 9999 9851', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-57');
  insert into public.text_log (to_norm, body, purpose, status) select '+642999999000', 'rb', 'rb_spare', 'queued' from generate_series(1, 200);
  j2 := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbfull', 'mobile', '029 9999 9852', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-57');
  delete from public.text_log where purpose = 'rb_spare'; delete from public.offer_hits where kind like 'report%';
  out := out || 'not to a number that stopped, nor past the day''s 200: ' || (j = '{"ok": true, "later": false, "send": null}'::jsonb and j2->'send' = 'null'::jsonb and j2->>'later' = 'true') || '; ';
  -- already on: at most once in 7 days
  update public.text_log set created_at = created_at - interval '3 days' where to_norm = '+642999999850'; n := 0;
  for i in 1 .. 4 loop
    j := public.report_public_text_signup(jsonb_build_object('first_name', 'Other', 'last_name', 'Person', 'mobile', '029 9999 9850', 'suburbs', jsonb_build_array('Rbdale'), 'stamp', good), 'rb-su-net-58');
    if j->'send'->>'log_id' is not null then n := n * 10 + i; perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-a' || i, null); end if;
    update public.text_log set created_at = created_at - case i when 3 then interval '4 days 1 hour' else interval '36 hours' end where to_norm = '+642999999850';
  end loop;
  out := out || 'already on: that text once in 7 days, not daily: ' || (n = 14) || '; ';

  -- ── the morning's run: a number stopped or on through another sign-up is never sent a first text ──
  delete from public.offer_hits where kind like 'report%';
  insert into public.report_signups (token_hash, first_name, last_name, mobile, mobile_norm, via, way_in, net_hash) values (repeat('e', 63) || '1', 'Rbtest', 'Rbtwo', '029 9999 9853', '02999999853', 'online', 'texts_page', repeat('b', 64)) returning id into sid;
  insert into public.report_texts (signup_id, suburb, suburbs, mobile, mobile_e164, status, consent_words, consent_at) values (sid, 'Rbvale', array['Rbvale'], '029 9999 9853', '+642999999853', 'waiting', 'Rb words', now());
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbother', 'email', 'rb-su-other@example.com', 'stamp', good), 'rb-su-net-59');
  insert into public.report_texts (signup_id, suburb, suburbs, mobile, mobile_e164, status, consent_words, consent_at, checked_at, stopped_at, stop_how) values ((j->>'id')::uuid, 'Rbvale', array['Rbvale'], '029 9999 9853', '+642999999853', 'stopped', 'Rb words', now(), now(), now(), 'page') returning * into q;
  ok := not exists (select 1 from jsonb_array_elements(public.report_texts_run()->'texts') e where e->>'to' = '+642999999853');
  update public.report_texts set status = 'checked', checked_at = now(), proven_at = now(), stopped_at = null, stop_how = null, seen_to = now() where id = q.id;
  out := out || 'owed a first text, but stopped on another sign-up of that number, or on there: none goes: ' || (ok and not exists (select 1 from jsonb_array_elements(public.report_texts_run()->'texts') e where e->>'to' = '+642999999853')) || '; ';
  update public.report_texts set status = 'unchecked' where id = q.id;
  out := out || 'neither any more: it goes: ' || exists (select 1 from jsonb_array_elements(public.report_texts_run()->'texts') e where e->>'to' = '+642999999853' and e->>'purpose' = 'report_first') || '; ';
  -- one more asked for whose text failed: the run sends that too (the page never says it failed)
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbfull', 'mobile', '029 9999 9852', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-60'); perform public.text_log_result((j->'send'->>'log_id')::uuid, null, 'MessageMedia said 500');
  out := out || 'one more that failed goes in the morning too: ' || (j->'send'->>'log_id' is not null and exists (select 1 from jsonb_array_elements(public.report_texts_run()->'texts') e where e->>'to' = '+642999999852')) || E';\n';

  -- ── "Ask Tim to call me", more than once ──
  select * into s from public.report_signups where mobile_norm = '02999999850'; tk := public.report_token(s.id); select * into l from public.leads where id = s.lead_id;
  perform public.report_public_more(tk, 'rb-su-net-50', '{"address": ""}');
  out := out || 'the follow-up trail''s own step is not an ask: ' || (public.report_public_report(tk, 'rb-su-net-50')->'more'->>'call' = 'false' and exists (select 1 from public.crm_tasks where lead_id = l.id and done_at is null)) || '; ';
  j := public.report_public_more(tk, 'rb-su-net-50', '{"call": "true"}'); perform public.report_public_mailed(s.id, 'call', null); j2 := public.report_public_more(tk, 'rb-su-net-50', '{"call": "true"}');
  out := out || 'asked: Tim told once, a repeat while his step is open is silent: ' || (j->>'call_new' = 'true' and j->'more'->>'call' = 'true' and not j2 ? 'call_new' and j2->'more'->>'call' = 'true') || '; ';
  -- long ago, and the step still open: still with Tim, on every page
  update public.report_signups set call_asked_at = now() - interval '20 days', call_mailed_at = now() - interval '20 days' where id = s.id; update public.crm_tasks set created_at = now() - interval '21 days' where lead_id = l.id and done_at is null;
  out := out || 'three weeks on with the step still open: still asked, and silent: ' || (public.report_public_report(tk, 'rb-su-net-50')->'more'->>'call' = 'true' and not public.report_public_more(tk, 'rb-su-net-50', '{"call": "true"}') ? 'call_new') || '; ';
  -- Tim ticks it: the line is back at once, though the trail's next step is already there
  perform set_config('request.jwt.claims', agent, true); perform public.agent_lead_step(l.id, jsonb_build_object('done', true, 'title', 'Rb next', 'due_on', (today + 5)::text)); perform set_config('request.jwt.claims', '', true);
  out := out || 'the step ticked, with another after it: the line is back: ' || (public.report_public_report(tk, 'rb-su-net-50')->'more'->>'call' = 'false' and exists (select 1 from public.crm_tasks where lead_id = l.id and done_at is null)) || '; ';
  update public.crm_tasks set done_at = now() where lead_id = l.id and done_at is null; n := (select count(*) from public.crm_tasks where lead_id = l.id);
  j := public.report_public_more(tk, 'rb-su-net-50', '{"call": "true"}'); select * into s from public.report_signups where id = s.id;
  out := out || 'asked again: the time set, a new step due now, Tim emailed again, the last email''s mark let go: ' || (j->>'call_new' = 'true' and j->>'tim_email' is not null and j->'person'->>'step' = 'true' and s.call_asked_at = now() and s.call_mailed_at is null and (select count(*) from public.crm_tasks where lead_id = l.id) = n + 1
    and exists (select 1 from public.crm_tasks where lead_id = l.id and done_at is null and due_at = now()) and not public.report_public_more(tk, 'rb-su-net-50', '{"call": "true"}') ? 'call_new') || '; ';
  -- no step to read (Tim took it off, or the lead is closed): 14 days
  delete from public.crm_tasks where lead_id = l.id; update public.report_signups set call_asked_at = now() - interval '13 days' where id = s.id; ok := public.report_public_report(tk, 'rb-su-net-50')->'more'->>'call' = 'true';
  update public.report_signups set call_asked_at = now() - interval '14 days 1 minute' where id = s.id; ok := ok and public.report_public_report(tk, 'rb-su-net-50')->'more'->>'call' = 'false';
  update public.leads set status = 'closed', closed_at = now(), closed_reason = 'other' where id = l.id; insert into public.crm_tasks (title, due_at, contact_id, source, lead_id, created_at) values ('Rb left open', now(), l.contact_id, 'lead', l.id, now() - interval '30 days');
  j := public.report_public_more(tk, 'rb-su-net-50', '{"call": "true"}'); j2 := public.report_public_more(tk, 'rb-su-net-50', '{"call": "true"}');
  out := out || 'no step to read: for 14 days; a closed lead: Tim told once in 14 days, with no step: ' || (ok and j->>'call_new' = 'true' and j->'person'->>'step' = 'false' and not j2 ? 'call_new' and j2->'more'->>'call' = 'true') || '; ';
  update public.leads set status = 'open', closed_at = null, closed_reason = null where id = l.id;
  out := out || 'the pages a text opens say the same: ' || (public.report_texts_page((select x from public.report_signups x where x.id = s.id))->'more'->>'call' = 'true') || E';\n';

  -- ── the emailed code never moves the texts, or Tim's call, to another number ──
  update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999850'; tk3 := public.report_public_text_email(tk, 'rb-su-net-50', 'rb-su-again@example.com')->>'token'; perform public.report_public_report(tk3, 'rb-su-net-61'); n := (select count(*) from public.text_log);
  j := public.report_public_texts(tk3, 'rb-su-net-61', '{"suburbs": ["Rbhill"], "mobile": "029 9999 9897"}'); j2 := public.report_public_texts(tk3, 'rb-su-net-61', '{"call": "true", "mobile": "029 9999 9897"}');
  out := out || 'a mobile typed with the emailed link is not looked at: the texts and the call stay with the checked number, nothing is texted: ' || (j->>'ok' = 'true' and j->'send' = 'null'::jsonb and j->'texts'->>'state' = 'on' and j2->>'mobile' = '029 9999 9850' and j2->>'checked' = 'true' and j2->>'hidden' = 'true'
    and n = (select count(*) from public.text_log) and (select bool_and(mobile_e164 = '+642999999850') from public.report_texts where signup_id = s.id)) || '; ';
  j := public.report_public_texts(tk3, 'rb-su-net-61', '{"stop": "true"}'); j2 := public.report_public_texts(tk3, 'rb-su-net-61', '{"suburbs": ["Rbvale"], "mobile": "029 9999 9897"}');
  out := out || 'a stop from it is honoured, and it can never turn them back on: ' || (j->'texts'->>'state' = 'stopped' and j2 = '{"ok": false, "reason": "phone_only"}'::jsonb and (select mobile_e164 = '+642999999850' and status = 'stopped' and stop_how = 'page' and suburbs = array['Rbhill'] from public.report_texts where signup_id = s.id and kind = 'sold')) || '; ';
  -- the emailed link opened on the phone that keeps this sign-up's own code: the page is told to go on with that code, and one open is counted
  n := (select open_count from public.report_signups where id = s.id); j := public.report_public_report_kept(tk3, 'rb-su-net-61', tk);
  ok := j->>'ok' = 'true' and j->>'mine' = 'true' and jsonb_array_length(j->'rows') > 0 and j->'texts'->>'mobile' = '029 9999 9850' and not j->'texts' ? 'hidden' and j->'texts'->>'state' = 'stopped' and (select open_count from public.report_signups where id = s.id) = n + 1;
  -- another sign-up's code, none of ours, or none: as an emailed link on any other device
  for r in select * from (values (public.report_token((select x.id from public.report_signups x where x.id <> s.id and x.opened_at is not null and x.email is null limit 1))), (public.report_token((select x.id from public.report_signups x where x.id <> s.id and x.email is not null limit 1))), (repeat('Q', 43)), (tk3), (''), (null)) x(k) loop
    j2 := public.report_public_report_kept(tk3, 'rb-su-net-61', r.k); ok := ok and j2->>'ok' = 'true' and not j2 ? 'mine' and j2->'texts'->>'hidden' = 'true' and j2->'texts'->'mobile' = 'null'::jsonb;
  end loop;
  j2 := public.report_public_report_kept(repeat('Q', 43), 'rb-su-net-61', tk);
  out := out || 'the emailed link opened on the same sign-up''s own phone: it goes on with its own code; with any other code kept, as before; a link not live is no way in: ' || coalesce(ok and j2 = '{"ok": false, "reason": "closed"}'::jsonb, false) || '; ';
  j := public.report_public_texts(tk, 'rb-su-net-50', '{"suburbs": ["Rbvale"]}');
  out := out || 'their phone''s own link can: ' || (j->'texts'->>'state' = 'on' and j->'send' = 'null'::jsonb and (select mobile_e164 = '+642999999850' from public.report_texts where signup_id = s.id and kind = 'sold')) || '; ';
  j := public.report_public_texts(tk, 'rb-su-net-50', '{"stop": "true"}'); j := public.report_public_texts(tk, 'rb-su-net-50', '{"suburbs": ["Rbvale"], "mobile": "029 9999 9896"}');
  out := out || 'the phone''s own link can, once their email is proven: ' || (j->'send'->>'to' = '+642999999896' and (select mobile_e164 = '+642999999896' and status = 'waiting' from public.report_texts where signup_id = s.id and kind = 'sold')) || E';\n';

  -- ── a number typed on someone's emailed report, by someone who may not hold it ──
  delete from public.offer_hits where kind like 'report%';
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbstranger', 'email', 'rb-su-stranger@example.com', 'stamp', good), 'rb-su-net-70'); tk := j->>'token'; sid := (j->>'id')::uuid; perform public.report_public_report(tk, 'rb-su-net-70');
  j := public.report_public_texts(tk, 'rb-su-net-70', '{"suburbs": ["Rbhill"], "mobile": "029 9999 9860"}'); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-s1', null);
  update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999860';
  -- waiting there: someone with another name is given a sign-up of their own, never that report's link
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbholder', 'last_name', 'Rbreal', 'mobile', '029 9999 9860', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-71'); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-s2', null);
  select * into s from public.report_signups where mobile_norm = '02999999860' and email is null;
  j2 := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-71');
  out := out || 'a number waiting on the emailed report of someone with another name: a sign-up of their own, and its link opens that: ' || coalesce(s.first_name = 'Rbholder' and j->'send'->>'body' like '% sale texts in Rbvale. Tap%' and j2->>'token' = public.report_token(s.id) and j2->>'first_name' = 'Rbholder'
    and j2->>'open' = 'false' and (select count(*) from public.report_texts where mobile_e164 = '+642999999860' and kind = 'sold') = 2, false) || '; ';
  -- several waiting: the one with no email, even when only the other's text has gone, and even for the other's own name
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbpair', 'email', 'rb-su-pair@example.com', 'stamp', good), 'rb-su-net-72'); perform public.report_public_report(j->>'token', 'rb-su-net-72');
  j := public.report_public_texts(j->>'token', 'rb-su-net-72', '{"suburbs": ["Rbhill"], "mobile": "029 9999 9861"}'); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-s3', null);
  update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999861';
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbpair', 'mobile', '029 9999 9861', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-73');
  ok := j->'send'->>'body' like '% sale texts in Rbhill. Tap%' and not exists (select 1 from public.report_signups where mobile_norm = '02999999861' and email is null); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-s4', null);
  update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999861';
  insert into public.report_signups (token_hash, first_name, last_name, mobile, mobile_norm, via, way_in, net_hash) values (repeat('e', 63) || '2', 'Rbtest', 'Rbown', '029 9999 9861', '02999999861', 'online', 'texts_page', repeat('b', 64)) returning id into sid;
  insert into public.report_texts (signup_id, suburb, suburbs, mobile, mobile_e164, status, consent_words, consent_at) values (sid, 'Rbvale', array['Rbvale'], '029 9999 9861', '+642999999861', 'waiting', 'Rb words', now()) returning * into q;
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbpair', 'mobile', '029 9999 9861', 'suburbs', jsonb_build_array('Rbdale'), 'stamp', good), 'rb-su-net-74');
  out := out || 'the same name: one more on that report, no second sign-up; several waiting: the one with no email: ' || (ok and j->'send'->>'body' like '% sale texts in Rbvale. Tap%' and (select ref_id = q.id from public.text_log where id = (j->'send'->>'log_id')::uuid)) || '; ';
  -- stopped there, never checked: not the holder's stop
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbstopper', 'email', 'rb-su-stopper@example.com', 'stamp', good), 'rb-su-net-75'); tk := j->>'token'; perform public.report_public_report(tk, 'rb-su-net-75');
  j := public.report_public_texts(tk, 'rb-su-net-75', '{"suburbs": ["Rbhill"], "mobile": "029 9999 9862"}'); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-s5', null); perform public.report_public_texts(tk, 'rb-su-net-75', '{"stop": "true"}');
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbholder', 'last_name', 'Rbreal', 'mobile', '029 9999 9862', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-76');   -- texted today already: owed
  update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999862';
  select e into j2 from jsonb_array_elements(public.report_texts_run()->'texts') e where e->>'to' = '+642999999862';
  ok := j->'send' = 'null'::jsonb and j2->>'purpose' = 'report_first'; perform public.text_log_result((j2->>'log_id')::uuid, 'rb-su-s6', null); update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999862';
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbholder', 'last_name', 'Rbreal', 'mobile', '029 9999 9862', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-76');
  out := out || 'a stop on a report that never checked the number keeps nobody out, on the form or in the morning''s run: ' || coalesce(ok and j->'send'->>'body' like '% sale texts in Rbvale. Tap%', false) || '; ';
  update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999862'; perform public.text_stop_number('+642999999862', 'reply', 'Replied: STOP');
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbholder', 'last_name', 'Rbreal', 'mobile', '029 9999 9862', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-76');
  out := out || 'a stop by reply still does, everywhere: ' || (j = '{"ok": true, "later": false, "send": null}'::jsonb and (select bool_and(status = 'stopped') from public.report_texts where mobile_e164 = '+642999999862')) || E';\n';

  -- ── Anna has the emailed report, signs up by text and proves the same email, then mistypes a change of number: Bruce holds that one ──
  delete from public.offer_hits where kind like 'report%';
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbanna', 'last_name', 'Rbfirst', 'email', 'rb-su-anna@example.com', 'stamp', good), 'rb-su-net-80'); perform public.report_public_report(j->>'token', 'rb-su-net-80');
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbanna', 'last_name', 'Rbfirst', 'mobile', '029 9999 9864', 'suburbs', jsonb_build_array('Rbhill'), 'stamp', good), 'rb-su-net-80'); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-b1', null);
  tk := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-80')->>'token'; perform public.report_public_report(public.report_public_text_email(tk, 'rb-su-net-80', 'rb-su-anna@example.com')->>'token', 'rb-su-net-80');
  select * into s from public.report_signups where token_hash = public.report_token_hash(tk);
  ok := s.email is null and s.email_proven_at is not null and not public.report_signup_wall(s);
  j := public.report_public_texts(tk, 'rb-su-net-80', '{"suburbs": ["Rbhill"], "mobile": "029 9999 9865"}'); ok := ok and j->'send'->>'to' = '+642999999865'; perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-b2', null);
  update public.text_log set created_at = created_at - interval '2 days' where to_norm in ('+642999999864', '+642999999865');
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbbruce', 'last_name', 'Rbsecond', 'mobile', '029 9999 9865', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-81'); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-b3', null);
  j2 := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-81'); select * into s2 from public.report_signups where mobile_norm = '02999999865';
  out := out || 'a number waiting on the sign-up of someone who proved an email another sign-up holds: a sign-up of their own, behind the wall: ' || coalesce(ok and s2.id <> s.id and s2.first_name = 'Rbbruce' and j->'send'->>'body' like '% sale texts in Rbvale. Tap%'
    and j2->>'token' = public.report_token(s2.id) and j2->>'first_name' = 'Rbbruce' and j2->>'open' = 'false' and s2.contact_id <> s.contact_id, false) || '; ';
  -- her earlier number, now someone else's: its new holder isn't taken for her either
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbcarol', 'last_name', 'Rbthird', 'mobile', '029 9999 9864', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-82');
  out := out || 'nor by the number that sign-up had before: ' || coalesce(j->'send'->>'to' = '+642999999864' and (select count(*) = 1 from public.report_signups where first_name = 'Rbcarol' and mobile_norm = s.mobile_norm and email is null), false) || E';\n';

  -- ── Tim turns texts back on for someone who asked him to ──
  delete from public.offer_hits where kind like 'report%'; ok := true; n := (select count(*) from public.text_log where status not in ('note', 'reply'));
  begin perform public.agent_report_text_start(s2.id, 'x'); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  perform set_config('request.jwt.claims', agent, true);
  ok := ok and public.agent_report_text_start(s2.id, 'x') = '{"ok": true, "again": true, "going": true}'::jsonb and public.agent_report_signups(s2.lead_id)->0->'texts'->'stop_mark' = 'null'::jsonb and not exists (select 1 from public.text_log where purpose = 'stop_lifted' and to_norm = '+642999999865');
  out := out || 'only Tim, and nothing is done for one that is on: ' || ok || '; ';
  tk2 := public.report_token(s2.id); perform public.report_public_texts(tk2, 'rb-su-net-81', '{"stop": "true"}'); update public.report_texts set seen_to = now() - interval '9 days', stopped_at = now() - interval '2 minutes 0.000001 seconds' where signup_id = s2.id;
  mark := public.agent_report_signups(s2.lead_id)->0->'texts'->>'stop_mark'; j := public.agent_report_text_start(s2.id, mark); select * into q from public.report_texts where signup_id = s2.id;
  select count(*) = 1 and bool_and(g.body like 'Tim turned texts back on % at ' || to_char(now() at time zone 'Pacific/Auckland', 'FMHH12') || ':__' || to_char(now() at time zone 'Pacific/Auckland', 'am, FMDD Mon YYYY') || ', % (%@%)'
    and g.status = 'note' and g.ref_id is null and g.created_at = now() - interval '2 minutes') into ok from public.text_log g where g.to_norm = '+642999999865' and g.purpose = 'stop_lifted';
  out := out || 'a stop on the page: on again, with who and when noted (dated just after that stop), and no sale from before texted: ' || (ok and j = '{"ok": true, "going": true}'::jsonb and q.status = 'checked' and q.checked_at is not null and q.stopped_at is null and q.stop_how is null and q.seen_to = now() and q.suburbs = array['Rbvale']) || '; ';
  update public.text_log set created_at = created_at - interval '1 hour' where to_norm = '+642999999865' and status = 'note'; perform public.text_stop_number('+642999999865', 'reply', 'Replied: STOP'); ok := public.text_stopped('+642999999865');
  -- the newest stop's time is what his page shows; and a stop on their page while stopped already is a new one
  out := out || 'his page says when they last asked: ' || ((public.agent_report_signups(s2.lead_id)->0->'texts'->>'last_stop_at')::timestamptz = (select greatest(t.stopped_at, (select max(g.created_at) from public.text_log g where g.to_norm = t.mobile_e164 and g.purpose = 'stop')) from public.report_texts t where t.signup_id = s2.id)) || '; ';
  update public.report_texts set stopped_at = now() - interval '3 days' where signup_id = s2.id; v := public.agent_report_signups(s2.lead_id)->0->'texts'->>'stop_mark';
  perform public.report_public_texts(tk2, 'rb-su-net-81', '{"stop": "true"}');
  begin perform public.agent_report_text_start(s2.id, v); j := '"lifted"'::jsonb; exception when others then j := to_jsonb(sqlerrm); end;
  out := out || 'a stop on their page while stopped already is not lifted by an older screen: ' || (j #>> '{}' like 'They''ve stopped again since you opened this.%' and (select stopped_at = now() and stop_how = 'page' from public.report_texts where signup_id = s2.id)) || '; ';
  -- a stop his page wasn't showing is never lifted: this STOP came after the page stop it showed; then no value, and another
  foreach v in array array[mark, null, '', 'x'] loop
    begin perform public.agent_report_text_start(s2.id, v); ok := false; exception when others then ok := ok and sqlerrm = case when coalesce(v, '') = '' then 'This page is out of date. Reload it, then try again.' else 'They''ve stopped again since you opened this. Reload the page to see it.' end; end;
  end loop;
  mark := public.agent_report_signups(s2.lead_id)->0->'texts'->>'stop_mark';
  -- and a second STOP while it is stopped already, which makes no new note: only their reply is kept
  j2 := public.report_texts_reply('rb-su-stop-2', '+642999999865', 'Stop.', 'rb-su-b3');
  begin perform public.agent_report_text_start(s2.id, mark); ok := false; exception when others then ok := ok and sqlerrm like 'They''ve stopped again since you opened this.%'; end;
  perform public.report_texts_reply('rb-su-reply-3', '+642999999865', 'Thanks Tim', 'rb-su-b3'); v := mark;
  update public.text_log set created_at = now() + interval '1 second' where provider_id = 'rb-su-stop-2';
  out := out || 'nor hidden behind an older date: ' || (exists (select 1 from public.text_log where provider_id = 'rb-su-stop-2') and (public.agent_report_signups(s2.lead_id)->0->'texts'->>'last_stop_at')::timestamptz = now() + interval '1 second') || '; ';
  mark := public.agent_report_signups(s2.lead_id)->0->'texts'->>'stop_mark';
  out := out || 'a stop his page was not showing is not lifted, nor with no value: ' || (ok and j2->>'stop' = 'true' and v ~ '^[0-9a-f]{32}$' and mark ~ '^[0-9a-f]{32}$' and mark <> v and public.text_stopped('+642999999865')
    and (select count(*) = 1 from public.text_log where to_norm = '+642999999865' and purpose = 'stop_lifted') and (select status = 'stopped' from public.report_texts where signup_id = s2.id)) || '; ';
  update public.offer_settings set texts_on = false where id; ok := public.text_stopped('+642999999865');
  j := public.agent_report_text_start(s2.id, mark); update public.offer_settings set texts_on = true where id; select * into q from public.report_texts where signup_id = s2.id;
  out := out || 'a stop by reply: lifted for the number, on again (while texting is off, Tim is told none goes): ' || (ok and j = '{"ok": true, "going": false}'::jsonb and not public.text_stopped('+642999999865') and q.status = 'checked' and public.report_public_report(tk2, 'rb-su-net-81')->'texts'->>'state' = 'on') || '; ';
  update public.text_log set created_at = created_at - interval '1 hour' where to_norm = '+642999999865' and status = 'note'; perform public.text_stop_number('+642999999865', 'reply', 'Replied: STOP');
  out := out || 'and one after that still stops it: ' || (public.text_stopped('+642999999865') and (select status = 'stopped' from public.report_texts where signup_id = s2.id)) || '; ';
  -- never checked: Anna's mistyped change of number, stopped from her report
  perform public.report_public_texts(tk, 'rb-su-net-80', '{"stop": "true"}'); ok := true;
  begin perform public.agent_report_text_start(s.id, 'x'); ok := false; exception when others then ok := ok and sqlerrm like 'Their number was never checked%'; end;
  begin perform public.agent_report_text_start(gen_random_uuid(), 'x'); ok := false; exception when others then ok := ok and sqlerrm like 'Their number was never checked%'; end;
  perform set_config('request.jwt.claims', '', true);
  out := out || 'a number never checked is refused, and nothing was sent by any of this: ' || (ok and (select status = 'stopped' from public.report_texts where signup_id = s.id) and n = (select count(*) from public.text_log where status not in ('note', 'reply'))) || E';\n';

  -- ── a text the texting company refused ──
  delete from public.offer_hits where kind like 'report%'; delete from public.text_log where ref_kind = 'report_texts' and status = 'failed';
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbrefused', 'mobile', '029 9999 9863', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-77'); select * into s from public.report_signups where mobile_norm = '02999999863';
  perform set_config('request.jwt.claims', agent, true); v := coalesce((select e->>'first_text' from jsonb_array_elements(public.agent_report_waiting()) e where e->>'id' = s.id::text), 'none');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, null, 'Not sent: rb');
  v := v || ',' || coalesce((select e->>'first_text' from jsonb_array_elements(public.agent_report_waiting()) e where e->>'id' = s.id::text), 'none');
  select * into q from public.report_texts where signup_id = s.id;
  for i in 1 .. 3 loop
    insert into public.text_log (to_norm, body, purpose, ref_kind, ref_id, status, error) values ('+642999999863', 'rb', 'report_first', 'report_texts', q.id, 'failed', 'MessageMedia said 403: rb');
    v := v || ',' || coalesce((select e->>'first_text' from jsonb_array_elements(public.agent_report_waiting()) e where e->>'id' = s.id::text), 'none');
  end loop;
  perform public.text_stop_number('+642999999863', 'reply', 'Replied: STOP'); v := v || ',' || coalesce((select e->>'first_text' from jsonb_array_elements(public.agent_report_waiting()) e where e->>'id' = s.id::text), 'none');
  out := out || 'Waiting to open says a first text has not gone, and why (stopped since: none is promised): ' || (v = 'none,owed,refused,refused,gave_up,stopped' and exists (select 1 from jsonb_array_elements(public.agent_report_waiting()) e where e ? 'first_text' and e->'first_text' = 'null'::jsonb)) || '; ';
  perform set_config('request.jwt.claims', '', true);
  j := public.report_texts_refused(); j2 := public.report_texts_refused();
  out := out || 'Tim told once a day, with how many and nobody''s name or number: ' || (j->>'tell_tim' = 'true' and j->>'tell' = 'refused' and j->>'refused' = '3' and j ? 'tim_email' and j::text !~ '9999 ?9863|Rbrefused' and j2 = '{"tell_tim": false}'::jsonb) || '; ';
  out := out || 'the limit''s own emails are not used up by it: ' || (public.report_text_cap() is null and public.report_texts_mark('warn')->>'tell' = 'warn' and public.report_texts_mark('cap')->>'tell' = 'cap' and public.report_texts_mark('refused') is null) || '; ';
  update public.offer_hits set at = at - interval '23 hours 20 minutes' where kind = 'report_text_refused'; ok := public.report_texts_mark('refused') is null;
  update public.offer_hits set at = at - interval '20 minutes' where kind = 'report_text_refused';
  out := out || 'and again from the next morning''s run, a few seconds short of a day later: ' || (ok and public.report_texts_refused()->>'tell_tim' = 'true') || E';\n';

  -- ── 068's limits, shared ──
  delete from public.offer_hits where kind like 'report%'; ok := true;
  for i in 1 .. 6 loop
    j := case when i % 2 = 0 then public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbmany', 'email', 'rb-su-m' || i || '@example.com', 'stamp', good), 'rb-su-net-20')
      else public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbmany', 'mobile', '029 9999 982' || i, 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-20') end;
    ok := ok and case when i <= 5 then j->>'ok' = 'true' else j->>'reason' = 'busy_network' end;
  end loop;
  out := out || 'five in ten minutes from one network, both ways in counted together: ' || ok || '; ';
  insert into public.offer_hits (kind, net) select 'report_signup', repeat('f', 64) from generate_series(1, 100);
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbmany', 'mobile', '029 9999 9829', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-21');
  out := out || 'the site''s 100 sign-ups a day too, Tim told once: ' || (j->>'reason' = 'busy_site' and j->>'tell_tim' = 'true' and public.report_public_text_signup(jsonb_build_object('stamp', good), 'rb-su-net-22')->>'tell_tim' is null) || '; ';

  -- ── quick with thousands ──
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '2 days' where created_at > now() - interval '2 days';
  if (select count(*) from public.market_sales) < 2000 then
    insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) select 'Rbtown ' || (x % 60), today - (x % 300), 500000 + x, 'other', x || ' Rbmany Street', 9, now() - interval '3 hours' from generate_series(1, 2500) x;
  end if;
  delete from public.report_cache where id = 1; perform public.report_cache_fresh();
  insert into public.report_signups (token_hash, first_name, last_name, mobile, mobile_norm, via, way_in, net_hash, last_sent_at)
    select encode(extensions.digest('rb-su-' || x, 'sha256'), 'hex'), 'Rbtest', 'Rbthousand', '02977' || (10000 + x), '02977' || (10000 + x), 'online', 'texts_page', repeat('b', 64), now() from generate_series(1, 3000) x;
  insert into public.report_texts (signup_id, suburb, suburbs, mobile, mobile_e164, status, consent_words, consent_at) select x.id, 'Rbvale', array['Rbvale'], x.mobile, '+64' || substr(x.mobile_norm, 2), 'waiting', 'Rb words', now() from public.report_signups x where x.last_name = 'Rbthousand';
  insert into public.text_log (to_norm, body, purpose, ref_kind, ref_id, status, sent_at, created_at) select x.mobile_e164, 'rb', 'report_first', 'report_texts', x.id, 'sent', now(), now() - interval '2 days' from public.report_texts x where x.mobile_e164 like '+642977%' and x.mobile_e164 > '+64297710300';
  t0 := clock_timestamp();
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbquick', 'mobile', '029 9999 9830', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-23');
  out := out || 'one sign-up among 3,000, with thousands of sales, under a second: ' || (j->'send'->>'log_id' is not null and clock_timestamp() - t0 < interval '1 second') || ' (' || round(extract(epoch from clock_timestamp() - t0)::numeric, 2) || 's); ';
  -- the morning run comes on a connection of its own: without this it would reuse the plans made above for a table of a few texts (on live, whose
  -- tables are known to be small, that took over a minute)
  discard plans;
  t0 := clock_timestamp(); j := public.report_texts_run();
  out := out || 'a run with 300 first texts owed: 199 go (one went above), in under 5 seconds: ' || (jsonb_array_length(j->'texts') = 199 and j->>'limit' = '200' and clock_timestamp() - t0 < interval '5 seconds') || ' (' || round(extract(epoch from clock_timestamp() - t0)::numeric, 2) || 's);';

  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' or out is null then 'PROBLEMS: ' || coalesce((select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g'))::text, 'a check gave no answer') else 'all checks passed' end || E'\n' || coalesce(out, '');
  raise exception 'ROLLBACK %', out;
end $t$;
