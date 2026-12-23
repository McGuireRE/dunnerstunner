-- Rollback test for migration 078 (tests/text-signup-rollback.js puts the migration inside the block). One statement applies it, runs the
-- checks and then raises, which undoes it all: nothing is kept. Lower case reads as expected; CAPITALS or "false" mean something was
-- wrong; the first line counts them. Everything it adds is invented (people named Rbtest, emails at example.com, suburbs Rbvale, Rbhill
-- and Rbdale, mobiles 029 9999 98xx). It turns texting on inside the block only. Nothing is texted or emailed: the database only hands
-- texts to the door, which never sees these. It prints true or false only. It locks the sign-ups' table and the settings row while it
-- runs (a few seconds), so on live it is run at a quiet time and never near 10am, when the day's texts go.
do $t$
declare out text := ''; j jsonb; j2 jsonb; ok boolean; v text; good text; code text; r record; s public.report_signups; s2 public.report_signups; q public.report_texts; q2 public.report_texts; l public.leads; c public.crm_contacts;
  today date := (now() at time zone 'Pacific/Auckland')::date; n int; t0 timestamptz; sid uuid; cid uuid; cid2 uuid; lid uuid; tk text; snap text; snap2 text; pl text;
  thirteen text[] := array['report_public_signup', 'report_public_texts', 'report_signup_join', 'report_public_more', 'report_public_open', 'report_public_report', 'report_text_cap', 'report_text_proven',
    'report_texts_run', 'text_log_result', 'agent_report_relab_tick', 'agent_report_signups', 'agent_report_waiting'];
  helpers text[] := array['report_signup_guard', 'report_names_check', 'report_tag_clean', 'report_text_pick', 'report_texts_limit', 'report_texts_used', 'report_texts_mark', 'report_text_already',
    'report_text_first', 'report_signup_reach'];
  doors text[] := array['report_public_text_signup', 'report_texts_tell'];
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  link text := 'https://packages.dunnerstunner.co.nz/sales-report/?s='; tail text := ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';
  others_before text; others_after text; meta_before text; meta_after text; trg_before text; trg_after text; pol_before text; pol_after text; signups_before text; signups_after text; rows_before text; rows_after text;
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected, so nothing was run'; end if;
  -- the thirteen it changes must be exactly the bodies 078 was written from: stop at once if not
  if exists (select 1 from (values __MD5S__) x(n, m)
      where (select string_agg(md5(p.prosrc), ',') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = x.n) is distinct from x.m) then
    raise exception 'STOPPED: one of the functions is not the body 078 was written from, so nothing was run'; end if;
  if exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(helpers || doors)) then raise exception 'STOPPED: 078 is here already'; end if;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all(thirteen);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_before
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(thirteen);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg_before from pg_trigger where not tgisinternal;
  select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) into pol_before from pg_policies x;
  select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into signups_before from public.report_signups x;
  select md5(coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.report_texts x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.text_log x), '')
    || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.leads x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.crm_contacts x), '')) into rows_before;

  $mig$__MIGRATION__$mig$;

  -- ── what it changes, and what it leaves ──
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all(thirteen || helpers || doors);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_after
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(thirteen) and p.oid::regprocedure::text <> 'report_text_cap(interval)';
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg_after from pg_trigger where not tgisinternal;
  select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) into pol_after from pg_policies x;
  select md5(coalesce(string_agg((to_jsonb(x) - 'way_in')::text, '|' order by x.id), '')) into signups_after from public.report_signups x;
  select md5(coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.report_texts x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.text_log x), '')
    || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.leads x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.crm_contacts x), '')) into rows_after;
  out := out || 'no other function changed: ' || (others_before = others_after) || '; the same thirteen, with their owner, grants and security: ' || (meta_before = meta_after)
    || '; no trigger or policy changed: ' || (trg_before = trg_after and pol_before = pol_after) || '; every sign-up as it was, each marked as come by the report: ' || (signups_before = signups_after
      and not exists (select 1 from public.report_signups where way_in <> 'report')) || '; requests, texts, leads and people untouched: ' || (rows_before = rows_after) || '; ';
  out := out || 'the two for the door are the service role''s only, the helpers nobody''s: ' || (
    (select count(*) = 2 and bool_and(has_function_privilege('service_role', p.oid, 'execute')) and not bool_or(has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute'))
       from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(doors))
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
  ok := j->>'ok' = 'true' and j->>'suburb' = 'Rbvale';
  j := public.report_public_report(tk, 'rb-su-net-1');
  select * into s from public.report_signups where id = s.id; select * into l from public.leads where id = s.lead_id; select * into c from public.crm_contacts where id = s.contact_id;
  out := out || 'the tap: number checked, texts on, the report open on the first suburb: ' || (ok and j->>'ok' = 'true' and j->>'first_name' = 'Rbtest' and jsonb_typeof(j->'rows') = 'array' and j->'texts'->>'state' = 'on' and j->'texts'->'suburbs' = '["Rbvale", "Rbhill"]'::jsonb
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
    and j->'send'->>'body' = 'You''re already getting home sale texts in Rbvale. Change your suburbs in your report: ' || link || code || tail and (select purpose = 'report_again' from public.text_log where id = (j->'send'->>'log_id')::uuid)) || '; ';
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-3', null);
  out := out || 'nothing of theirs changed, even once it is sent (their next sale text is not put off): ' || ((select to_jsonb(x)::text from public.report_texts x where x.id = q.id) = snap2 and (select to_jsonb(x)::text from public.report_signups x where x.id = s.id) = snap
    and (select count(*) from public.report_signups) = n) || '; ';
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Other', 'last_name', 'Person', 'mobile', '029 9999 9802', 'suburbs', jsonb_build_array('Rbdale'), 'stamp', good), 'rb-su-net-7');
  out := out || 'a second time that day: the same answer, no text: ' || (j->>'ok' = 'true' and j->>'later' = 'false' and j->'send' = 'null'::jsonb) || '; ';
  out := out || 'that link opens their own report: ' || (public.report_public_text_open(code, 'rb-su-net-6')->>'token' = public.report_token(s.id)) || '; ';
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
  t0 := clock_timestamp(); j := public.report_texts_run();
  out := out || 'a run with 300 first texts owed: 199 go (one went above), in under 5 seconds: ' || (jsonb_array_length(j->'texts') = 199 and j->>'limit' = '200' and clock_timestamp() - t0 < interval '5 seconds') || ' (' || round(extract(epoch from clock_timestamp() - t0)::numeric, 2) || 's);';

  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' or out is null then 'PROBLEMS: ' || coalesce((select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g'))::text, 'a check gave no answer') else 'all checks passed' end || E'\n' || coalesce(out, '');
  raise exception 'ROLLBACK %', out;
end $t$;
