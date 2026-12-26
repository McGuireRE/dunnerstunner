-- Rollback test for migration 110 (tests/report-ways-in-rollback.js puts the migration inside the block). One statement applies it, runs the
-- checks and then raises, which undoes it all: nothing is kept. Lower case reads as expected; CAPITALS mean something was wrong; the first line
-- counts them. Everything it adds is invented (people named Rwtest, emails at example.com, suburbs Rwvale and Rwhill, mobiles 029 9999 97xx).
-- Texting is on inside the block only; nothing is texted or emailed (the database only hands them to the door, which never sees these). On live:
-- at a quiet time, away from 10am and from each quarter hour, as 078's. It waits at most 3 seconds for any lock, then stops with nothing done.
do $t$
declare out text := ''; good int := 0; bad int := 0; j jsonb; j2 jsonb; j3 jsonb; r record; s public.report_signups; s2 public.report_signups; s3 public.report_signups; l public.leads; l2 public.leads; c public.crm_contacts; pl public.person_links; q public.report_texts;
  today date := (now() at time zone 'Pacific/Auckland')::date; stamp text; tk text; tk2 text; mt text; lt text; snap text; cid uuid; lid uuid; n int; code text;
  mine text[] := array['report_public_signup', 'report_signup_guard', 'report_signup_wall', 'report_signup_join', 'report_email_proven', 'report_public_report', 'report_public_report_kept', 'report_public_more', 'report_public_texts', 'report_texts_shown',
    'report_texts_page', 'report_public_text_open', 'report_text_proven', 'report_public_text_email', 'agent_report_signups', 'agent_report_follow', 'agent_report_moves'];
  helpers text[] := array['report_tag_reader', 'report_signup_known', 'report_phone_only', 'report_texts_side', 'report_more_mask', 'report_signup_own', 'report_known_note'];
  doors text[] := array['report_public_open_from', 'report_public_photos_from'];
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  others_before text; others_after text; meta_before text; meta_after text; trg_before text; trg_after text; rows_before text; rows_after text;
begin
  perform set_config('lock_timeout', '3s', true);
  if exists (select 1 from (values __MD5S__) x(n, m) where (select string_agg(md5(p.prosrc), ',') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = x.n) is distinct from x.m) then
    raise exception 'STOPPED: one of the functions is not the body 110 was written from, so nothing was run'; end if;
  if exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (helpers || doors)) then raise exception 'STOPPED: 110 is here already'; end if;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (mine);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (mine);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) || (select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) from pg_policies x) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into rows_before from public.report_signups x;

  __MIGRATION__

  -- ── what it changes, and what it leaves ──
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (mine || helpers || doors);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (mine);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) || (select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) from pg_policies x) into trg_after from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg((to_jsonb(x) - array['instant_at', 'repeat_of', 'mail_gave'])::text, '|' order by x.id), '')) into rows_after from public.report_signups x;
  CHECK(others_before = others_after, 'no other function changed');
  CHECK(meta_before = meta_after, 'the changed ones keep their owner, grants and security');
  CHECK(trg_before = trg_after, 'no trigger or policy changed');
  CHECK(rows_before = rows_after and not exists (select 1 from public.report_signups where instant_at is not null or repeat_of is not null or mail_gave <> '{}'), 'every sign-up from before is as it was');
  CHECK((select count(*) = 2 and bool_and(has_function_privilege('service_role', p.oid, 'execute')) and not bool_or(has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (doors)), 'the two for the door are the service role''s only');
  CHECK((select count(*) = 7 and not bool_or(has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('service_role', p.oid, 'execute')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (helpers)), 'nobody can call the small ones');

  -- ── room to work in ──
  update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id;
  update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  delete from public.offer_hits where kind like 'report%';
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values
    ('Rwvale', today - 3, 612000, 'other', '21 Rwexample Street', 24, now() - interval '3 hours'), ('Rwhill', today - 5, 700000, 'other', '1 Rwhill Road', 10, now() - interval '3 hours');
  delete from public.report_cache where id = 1;
  stamp := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint);

  -- ── the readers of Tim's emails: one list ──
  CHECK((select bool_and(public.report_tag_reader(t)) from unnest(array['email', 'newsletter', 'activepipe', 'email-2026', 'activepipe-spring', 'EMAIL']) t), 'his emails'' tags go straight in');
  CHECK((select not bool_or(public.report_tag_reader(t)) from unnest(array['', null, 'print', 'print-letters', 'text', 'front', 'website', 'facebook', 'emails', 'email_', 'newsletter-2', 'my-email', 'activepipes', 'email 1']) t), 'every other tag, and none, gets the form');
  j := public.report_public_open_from('rw-net-0', 'email-december'); j2 := public.report_public_open('rw-net-0'); j3 := public.report_public_open_from('rw-net-0', 'print');
  CHECK(j->>'reader' = 'true' and exists (select 1 from jsonb_array_elements(j->'rows') e where e->>1 = '21 Rwexample Street') and j ? 'stamp' and j ? 'look', 'a reader gets the rows at once');
  CHECK(not (j ? 'more') and not (j ? 'first_name') and not (j ? 'consent_ask') and not (j->'texts' ? 'state'), 'and no answers, name or texts of anyone''s');
  CHECK((j3 - 'stamp') = (j2 - 'stamp') and not (j3 ? 'rows'), 'anyone else gets the public page as before');
  insert into public.offer_hits (kind, net) select 'report_reader', public.offer_net('rw-net-0b') from generate_series(1, 240);
  j := public.report_public_open_from('rw-net-0b', 'email'); CHECK(j->>'ok' = 'true' and not (j ? 'rows') and not (j ? 'reader'), 'past its own limit a reader gets the form, never an error');
  j := public.report_public_photos_from('rw-net-0', 'email', '{}'); CHECK(j->>'ok' = 'true' and j->'photos' = '{}'::jsonb, 'their photos open');
  CHECK(public.report_public_photos_from('rw-net-0', 'print', '{}')->>'reason' = 'closed', 'and only theirs');
  CHECK(public.report_public_photos_from('rw-net-0', 'email', array(select gen_random_uuid() from generate_series(1, 25)))->>'reason' = 'too_many', 'at most 24 homes at a time');
  insert into public.offer_hits (kind, net) select 'report_reader_photos', public.offer_net('rw-net-0c') from generate_series(1, 600);
  CHECK(public.report_public_photos_from('rw-net-0c', 'email', '{}')->>'reason' = 'busy_network', 'with a limit of their own');
  CHECK(not exists (select 1 from public.report_signups where net_hash = public.offer_net('rw-net-0')), 'nothing is kept about a reader');

  -- ── a new email: in at once ──
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwnew', 'email', 'RW-new@example.com', 'stamp', stamp, 'tag', 'print-letters', 'via', 'print'), 'rw-net-1');
  select * into s from public.report_signups where email_ask = 'rw-new@example.com'; select * into l from public.leads where id = s.lead_id; select * into c from public.crm_contacts where id = s.contact_id;
  tk := j->>'phone'; mt := j->>'token';
  CHECK(j->>'ok' = 'true' and j->>'send' = 'true' and j->>'id' = s.id::text and j->>'email' = 'rw-new@example.com', 'a new email: kept, and its link to send');
  CHECK(length(tk) = 43 and length(mt) = 43 and tk <> mt and s.token_hash = public.report_token_hash(tk) and s.email_token_hash = public.report_token_hash(mt), 'the phone''s code is not the email''s');
  CHECK(s.email is null and s.email_proven_at is null and s.instant_at is not null and s.repeat_of is null and s.opened_at is not null, 'the email is only typed');
  CHECK(l.status = 'open' and l.came_from = 'Dunedin sales report, printed QR code (print-letters)' and l.contact_id = c.id and c.relationship = 'lead' and c.created_at = now(), 'the person and the lead are made straight away, with where they came from');
  CHECK(not exists (select 1 from public.crm_contact_methods where contact_id = c.id), 'the email is not on their record');
  j := public.report_public_report(tk, 'rw-net-1');
  CHECK(j->>'ok' = 'true' and not (j ? 'limited') and jsonb_array_length(j->'rows') > 0 and j->>'first_name' = 'Rwtest', 'the whole report opens on the phone''s code');
  CHECK(j->'mail' = '{"to": "rw-new@example.com", "failed": false}'::jsonb and j->'more'->>'email' = 'false' and j->'more'->>'off' = 'false', 'it is told where the link went, and that the email is not confirmed');
  perform public.report_public_mailed(s.id, 'link', 'no'); CHECK(public.report_public_report(tk, 'rw-net-1')->'mail'->>'failed' = 'true', 'and when it did not go');
  perform public.report_public_mailed(s.id, 'link', null);
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_report_signups(l.id)->0; CHECK(j->'email' = 'null'::jsonb and j->>'email_typed' = 'rw-new@example.com', 'Tim sees the email as typed, never as theirs');
  CHECK((select e->>'email_typed' from jsonb_array_elements(public.agent_report_follow()) e where e->>'id' = s.id::text) = 'rw-new@example.com', 'on his list too');
  CHECK(not exists (select 1 from jsonb_array_elements(public.agent_report_waiting()) e where e->>'id' = s.id::text), 'they are not in Waiting to open');
  perform set_config('request.jwt.claims', '', true);
  j := public.report_public_more(tk, 'rw-net-1', '{"consent": true, "timing": "soon"}'); select * into s from public.report_signups where id = s.id;
  CHECK(not s.consent and j->'more'->>'consent' = 'false' and s.timing = 'soon', 'the market update waits for a confirmed email; their timing is kept');

  -- ── the same email again: the same answer, and nothing of the first one's ──
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwother', 'last_name', 'Rwname', 'email', 'rw-new@example.com', 'stamp', stamp), 'rw-net-2');
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwother', 'last_name', 'Rwname', 'email', 'rw-fresh@example.com', 'stamp', stamp), 'rw-net-3');
  CHECK((select string_agg(k, ',' order by k) from jsonb_object_keys(j) k) = (select string_agg(k, ',' order by k) from jsonb_object_keys(j2) k) and j->>'send' = j2->>'send' and length(j->>'phone') = length(j2->>'phone') and j->'contact' = j2->'contact', 'a known email and a new one: the same answer in every part');
  select * into s2 from public.report_signups where id = (j->>'id')::uuid; tk2 := j->>'phone';
  CHECK(s2.repeat_of = s.id and s2.contact_id is null and s2.lead_id is null and tk2 not in (tk, mt), 'a repeat: this phone''s own row and code, no person and no lead');
  CHECK(j->>'token' = mt, 'the email carries the first sign-up''s own link');
  CHECK((select count(*) from public.leads where came_from like 'Dunedin sales report%' and created_at = now()) = 2, 'one lead for each email');
  j := public.report_public_report(tk2, 'rw-net-2'); j3 := public.report_public_report(j2->>'phone', 'rw-net-3');
  CHECK((j - array['mail', 'rows', 'look']) = (j3 - array['mail', 'rows', 'look']) and j->'mail'->>'to' = 'rw-new@example.com' and j3->'mail'->>'to' = 'rw-fresh@example.com', 'and their two reports read the same');
  CHECK(j->>'first_name' = 'Rwother' and j->'more'->'timing' = 'null'::jsonb and position('Rwtest' in j::text) = 0, 'only the name they typed; none of the first one''s answers');
  CHECK((select dismissed_at is null from public.report_signups where id = s2.id), 'opening it dismisses nothing');
  j := public.report_public_more(tk2, 'rw-net-2', '{"address": "9 Rwelse Road, Rwvale", "call": true, "consent": true, "timing": "year", "own": "no"}'); select * into l from public.leads where id = s.lead_id; select * into s2 from public.report_signups where id = s2.id;
  CHECK(l.notes like 'Sales report, % not confirmed: another phone gave the email rw-new@example.com as Rwother Rwname. It gave the address 9 Rwelse Road, Rwvale, is thinking of moving in 6 to 12 months, doesn''t own a home in Dunedin, asked Tim to call them.' and l.notes not like E'%\n%', 'what a repeat gives is one line in the known lead''s notes');
  CHECK(l.said not like '%Rwelse%' and l.kind = 'buyer' and l.property_id is null and not s2.consent and (select address = '' and timing = 'soon' and call_asked_at is null from public.report_signups where id = s.id) and not exists (select 1 from public.crm_tasks where lead_id = l.id and title like 'Call them%'), 'and nothing else of theirs changes');
  CHECK(j->>'call_new' = 'true' and j->>'lead_id' = l.id::text and j->'person'->>'repeat' = 'true' and j->'person'->'email' = 'null'::jsonb and j->'person'->>'email_typed' = 'rw-new@example.com', 'Tim''s email about the call says it is not confirmed');
  CHECK(j->'more' = '{"address": true, "timing": "year", "call": true, "consent": false, "wants": false, "own": "no", "away": null}'::jsonb, 'their own page remembers it');
  perform public.report_public_more(tk2, 'rw-net-2', '{"address": "9 Rwelse Road, Rwvale", "timing": "year", "call": true}'); CHECK((select notes from public.leads where id = l.id) = l.notes, 'the same again adds nothing');
  for n in 1 .. 14 loop perform public.report_public_more(tk2, 'rw-net-2', jsonb_build_object('address', n || ' Rwspam Road, Rwvale')); end loop;
  CHECK((select (length(notes) - length(replace(notes, 'not confirmed: ', ''))) / length('not confirmed: ') from public.leads where id = l.id) = 10, 'at most ten lines a day');
  update public.leads set notes = 'Tim''s own words' where id = l.id;

  -- ── the emailed link is opened: on the same sign-up, person and lead ──
  j := public.report_public_report(mt, 'rw-net-4'); select * into s from public.report_signups where id = s.id;
  CHECK(j->>'ok' = 'true' and jsonb_array_length(j->'rows') > 0 and not (j ? 'mail') and j->'more'->>'email' = 'true' and j->>'first_name' = 'Rwtest', 'the emailed link opens the report');
  CHECK(s.email = 'rw-new@example.com' and s.email_proven_at is not null and s.contact_id = c.id and s.lead_id = l.id, 'the email is theirs now');
  CHECK((select got = 'given' from public.crm_contact_methods where contact_id = c.id and kind = 'email' and value_norm = 'rw-new@example.com'), 'it is on their record');
  CHECK((select said like '%Confirmed their email: rw-new@example.com.' and notes = 'Tim''s own words' from public.leads where id = l.id), 'and in the lead''s words');
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_report_signups(l.id)->0; CHECK(j->>'email' = 'rw-new@example.com' and j->'email_typed' = 'null'::jsonb and (select e->'email_typed' = 'null'::jsonb from jsonb_array_elements(public.agent_report_follow()) e where e->>'id' = s.id::text), 'not confirmed is gone from Tim''s side');
  perform set_config('request.jwt.claims', '', true);
  -- what the owner gives through the link, and the phone that typed the email (it may be a stranger's)
  j := public.report_public_texts(mt, 'rw-net-4', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9701"}'); lt := j->'send'->>'body';
  CHECK(j->'texts'->>'mobile' = '029 9999 9701' and j->'texts'->>'state' = 'waiting' and j->'send'->>'to' = '+642999999701', 'the emailed link may give a mobile when none was given');
  j := public.report_public_more(mt, 'rw-net-4', '{"address": "5 Rwhome Street, Rwvale", "timing": "watching", "own": "here", "away": "yes", "call": true, "consent": true}');
  CHECK((select consent and address = '5 Rwhome Street, Rwvale' from public.report_signups where id = s.id) and (select marketing_consent = 'opted_in' from public.crm_contacts where id = c.id) and j->'more'->>'consent' = 'true', 'and say yes to the market update');
  j := public.report_public_report(tk, 'rw-net-1');
  CHECK(j->'more' = '{"address": false, "timing": null, "call": false, "consent": false, "wants": false, "off": false, "email": false}'::jsonb and j->'texts'->>'on' = 'false' and j->'texts'->>'state' = 'none' and j::text !~ '9701|Rwhome|rw-new@', 'the phone that typed the email is told none of it');
  j := public.report_public_texts(tk, 'rw-net-1', '{"stop": true}'); CHECK(j->>'ok' = 'true' and position('9701' in j::text) = 0 and (select status = 'waiting' from public.report_texts where signup_id = s.id), 'it cannot stop their texts');
  CHECK(public.report_public_texts(tk, 'rw-net-1', '{"suburbs": ["Rwhill"], "mobile": "029 9999 9702"}')->>'reason' = 'off', 'nor change them');
  j := public.report_public_texts(tk, 'rw-net-1', '{"call": true}'); CHECK(j->'mobile' = 'null'::jsonb and position('9701' in j::text) = 0, 'nor learn the number by asking for a call');
  CHECK(public.report_public_texts(tk, 'rw-net-1', '{"call": true, "mobile": "029 9999 9703"}')->>'mobile' = '029 9999 9703' and (select count(*) = 1 from public.report_texts where signup_id = s.id), 'a call asks on the number typed there, kept nowhere');
  j := public.report_public_more(tk, 'rw-net-1', '{"consent": true, "timing": "watching"}'); CHECK(j->'more'->>'timing' = 'watching' and j->'more'->>'consent' = 'false' and j->'more'->>'address' = 'false', 'it sees again only what it now says itself');
  code := substring(lt from '\?s=([A-Za-z0-9_-]{12}) '); perform public.text_log_result((select id from public.text_log where ref_kind = 'report_texts' and to_norm = '+642999999701'), 'rw-1', null);
  j := public.report_public_text_open(code, 'rw-net-5'); CHECK(j->>'ok' = 'true' and j->>'token' = mt and j->'texts'->>'mobile' = '029 9999 9701' and j->'texts'->>'state' = 'on', 'their text''s link opens with their own code');
  CHECK((select count(*) = 1 from public.crm_contact_methods where contact_id = c.id and kind = 'mobile' and value_norm = '02999999701'), 'and the checked number goes on their record');
  j := public.report_public_report(tk, 'rw-net-1'); CHECK(j->'texts'->>'state' = 'none' and position('9701' in j::text) = 0, 'the phone still hears nothing');

  -- ── a phone that opens its own emailed link sees everything ──
  s3 := null; select * into s3 from public.report_signups where email_ask = 'rw-fresh@example.com'; tk2 := j2->>'phone'; mt := j2->>'token';
  j := public.report_public_texts(tk2, 'rw-net-3', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9704"}');
  CHECK(j->'texts'->>'mobile' = '029 9999 9704' and j->'send' <> 'null'::jsonb, 'the mobile is asked inside the report');
  j := public.report_public_report(mt, 'rw-net-6'); CHECK(j->'texts'->>'hidden' = 'true' and j->'texts'->'mobile' = 'null'::jsonb and position('9704' in j::text) = 0, 'the emailed link never shows a mobile typed on the phone');
  CHECK(public.report_public_report(tk2, 'rw-net-3')->'more'->>'email' = 'false', 'opened elsewhere, the phone is not told');
  j := public.report_public_report_kept(mt, 'rw-net-3', tk2); CHECK(j->>'mine' = 'true' and j->'texts'->>'mobile' = '029 9999 9704', 'opened on the phone itself: it keeps its own code and number');
  j := public.report_public_report(tk2, 'rw-net-3'); CHECK(j->'more'->>'email' = 'true' and not (j ? 'mail'), 'and is confirmed from then on');
  perform public.report_public_more(tk2, 'rw-net-3', '{"consent": true}'); CHECK((select consent from public.report_signups where id = s3.id), 'so it may say yes to the market update');
  j := public.report_public_report_kept(tk, 'rw-net-1', tk); CHECK((select not 'same' = any (mail_gave) from public.report_signups where id = s.id), 'the phone''s own code alone proves nothing');

  -- ── someone on record has the email: never matched, asked once the link is opened ──
  insert into public.crm_contacts (kind, display_name, legal_name, first_name, last_name, lead_source, marketing_consent) values ('person', 'Rwtest Rwclient', 'Rwtest Rwclient', 'Rwtest', 'Rwclient', 'rw', 'unknown') returning id into cid;
  perform public.lead_method(cid, 'email', 'rw-client@example.com', null, 'given', null, null);
  insert into public.leads (kind, place, came_from, said, created_by) values ('buyer', '', 'Dunedin sales report, online', 'Rw words', 'rw') returning id into lid; update public.leads set contact_id = cid where id = lid; perform public.lead_people_put(lid, cid, 'buyer', true);
  select md5((select to_jsonb(x)::text from public.crm_contacts x where x.id = cid) || (select to_jsonb(x)::text from public.leads x where x.id = lid) || (select string_agg(to_jsonb(x)::text, '|') from public.crm_contact_methods x where x.contact_id = cid)) into snap;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwclient', 'email', 'rw-client@example.com', 'stamp', stamp), 'rw-net-7');
  select * into s from public.report_signups where id = (j->>'id')::uuid; select * into pl from public.person_links where source = 'lead' and source_id = s.lead_id;
  CHECK(s.contact_id <> cid and s.lead_id <> lid and s.repeat_of is null, 'a client''s email, typed: a new person and a lead of their own');
  CHECK(pl.matched_by = 'new' and pl.doubt_contact_id = cid and pl.doubt like 'Same name as %' and pl.doubt not like '%email%', 'only the name is asked about, as for any new person');
  CHECK(snap = (select md5((select to_jsonb(x)::text from public.crm_contacts x where x.id = cid) || (select to_jsonb(x)::text from public.leads x where x.id = lid) || (select string_agg(to_jsonb(x)::text, '|') from public.crm_contact_methods x where x.contact_id = cid))), 'the client and their lead are untouched');
  perform public.report_public_more(j->>'phone', 'rw-net-7', '{"address": "7 Rwclient Street, Rwvale"}');
  CHECK((select kind = 'seller' from public.leads where id = s.lead_id) and exists (select 1 from public.crm_property_links where contact_id = s.contact_id and role = 'owner') and not exists (select 1 from public.crm_property_links where contact_id = cid), 'an address typed is the new person''s, never the client''s');
  j2 := public.report_public_report(j->>'token', 'rw-net-8'); select * into pl from public.person_links where source = 'lead' and source_id = s.lead_id;
  CHECK(pl.doubt like 'Same name and the same email as %' and pl.doubt_contact_id = cid and (select count(*) = 2 from public.crm_contact_methods where kind = 'email' and value_norm = 'rw-client@example.com'), 'once the link is opened: Same person?, with the email');
  CHECK(snap = (select md5((select to_jsonb(x)::text from public.crm_contacts x where x.id = cid) || (select to_jsonb(x)::text from public.leads x where x.id = lid) || (select string_agg(to_jsonb(x)::text, '|') from public.crm_contact_methods x where x.contact_id = cid))), 'and still nothing of the client''s has changed');
  -- after Tim's "Same person", what the phone types changes no person
  perform set_config('request.jwt.claims', agent, true); perform public.agent_person_link_resolve(pl.id, true); perform set_config('request.jwt.claims', '', true);
  select * into s from public.report_signups where id = s.id; select * into c from public.crm_contacts where id = cid;
  j3 := public.report_public_more(j->>'phone', 'rw-net-7', '{"timing": "soon", "consent": true}');
  CHECK((select marketing_consent from public.crm_contacts where id = cid) = c.marketing_consent and not exists (select 1 from public.crm_profiles where contact_id = cid and timeframe = 'Next 6 months'), 'joined by Tim: the phone''s answers touch neither record');
  j3 := public.report_public_more(j->>'token', 'rw-net-8', '{"consent": true}'); CHECK((select marketing_consent from public.crm_contacts where id = cid) = 'opted_in', 'the emailed link''s yes does count');

  -- joined by Tim before the link was opened: the email goes on the record he kept
  insert into public.crm_contacts (kind, display_name, legal_name, first_name, last_name, lead_source, marketing_consent) values ('person', 'Rwtest Rwjoin', 'Rwtest Rwjoin', 'Rwtest', 'Rwjoin', 'rw', 'unknown') returning id into cid;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwjoin', 'email', 'rw-join@example.com', 'stamp', stamp), 'rw-net-9'); select * into s from public.report_signups where id = (j->>'id')::uuid;
  perform set_config('request.jwt.claims', agent, true); perform public.agent_person_link_resolve((select id from public.person_links where source = 'lead' and source_id = s.lead_id), true); perform set_config('request.jwt.claims', '', true);
  perform public.report_public_report(j->>'token', 'rw-net-10'); select * into s from public.report_signups where id = s.id;
  CHECK(s.contact_id = cid and s.email = 'rw-join@example.com' and exists (select 1 from public.crm_contact_methods where contact_id = cid and value_norm = 'rw-join@example.com'), 'Same person first, then the link: the email goes on the record kept');

  -- ── sign-ups from before: as they were ──
  insert into public.report_signups (id, token_hash, first_name, last_name, email, mobile, mobile_norm, via, net_hash) select x, public.report_token_hash(public.report_token(x)), 'Rwtest', 'Rwold', 'rw-old@example.com', '029 9999 9710', '02999999710', 'online', repeat('b', 64) from (select gen_random_uuid() x) y returning * into s;
  tk := public.report_token(s.id); j := public.report_public_report(tk, 'rw-net-11'); select * into s from public.report_signups where id = s.id;
  CHECK(j->>'ok' = 'true' and jsonb_array_length(j->'rows') > 0 and not (j ? 'mail') and j->'more'->>'email' = 'true' and j->'texts'->>'mobile' = '029 9999 9710' and s.lead_id is not null and s.instant_at is null, 'an old emailed link opens as it did');
  perform public.report_public_more(tk, 'rw-net-11', '{"consent": true, "timing": "soon"}'); CHECK((select consent and mail_gave = '{}' from public.report_signups where id = s.id), 'and its yes counts');
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwold', 'email', 'rw-old@example.com', 'stamp', stamp), 'rw-net-12'); select * into s2 from public.report_signups where id = (j->>'id')::uuid;
  CHECK(s2.repeat_of = s.id and j->>'token' = tk and j->>'phone' <> tk and position('9710' in public.report_public_report(j->>'phone', 'rw-net-12')::text) = 0, 'their email typed again: their own link by email, nothing of theirs on the phone');
  -- "Use a different email" on a repeat: a sign-up of its own when no one has it
  perform public.report_public_texts(j->>'phone', 'rw-net-12', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9711"}');
  CHECK((select notes like '%It gave the mobile 029 9999 9711 for sale texts, not checked yet.' from public.leads where id = s.lead_id), 'a mobile given on a repeat is a line for Tim');
  j2 := public.report_public_text_email(j->>'phone', 'rw-net-12', 'rw-mine@example.com'); select * into s2 from public.report_signups where id = s2.id;
  CHECK(j2->>'now' = 'true' and j2->>'send' = 'true' and j2->>'email' = 'rw-mine@example.com' and s2.repeat_of is null and s2.lead_id is not null and s2.lead_id <> s.lead_id and s2.token_hash = public.report_token_hash(j->>'phone'), 'a different email on a repeat: a lead of its own, the same phone code');
  j2 := public.report_public_text_email(j->>'phone', 'rw-net-12', 'rw-old@example.com'); select * into s2 from public.report_signups where id = s2.id;
  CHECK(j2->>'now' = 'true' and s2.repeat_of is null and s2.email_ask = 'rw-old@example.com' and j2->>'token' = public.report_email_token(s2.id, 'rw-old@example.com'), 'a lead that already is one stays one, whatever email it then gives');
  j2 := public.report_public_text_email(j->>'phone', 'rw-net-12', 'rw-mine@example.com'); j2 := public.report_public_text_email(j->>'phone', 'rw-net-12', 'rw-mine@example.com');
  CHECK(j2->>'reason' = 'too_many_emails', 'three a day from one report');
  REFUSED(perform public.report_public_text_email(j->>'phone', 'rw-net-12', 'not an email'), 'Please check your email address', 'an email that is not one');

  -- a repeat moved to another email someone has, and one whose lead Tim deleted
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwmove', 'email', 'rw-old@example.com', 'stamp', stamp), 'rw-net-13');
  j2 := public.report_public_text_email(j->>'phone', 'rw-net-13', 'rw-new@example.com'); CHECK((select repeat_of from public.report_signups where id = (j->>'id')::uuid) = (select id from public.report_signups where email = 'rw-new@example.com') and j2->>'token' = public.report_email_token((select id from public.report_signups where email = 'rw-new@example.com'), 'rw-new@example.com'), 'a repeat follows the email it gives');
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwjunk', 'email', 'rw-junk@example.com', 'stamp', stamp), 'rw-net-14');
  update public.report_signups set lead_id = null where id = (j->>'id')::uuid;
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwreal', 'email', 'rw-junk@example.com', 'stamp', stamp), 'rw-net-15'); CHECK((select repeat_of is null and lead_id is not null from public.report_signups where id = (j2->>'id')::uuid), 'an email whose unconfirmed lead was deleted makes a new lead');

  -- ── a sale text's sign-up gives its email: the report opens at once, the link still proves it ──
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwtexter', 'mobile', '029 9999 9720', 'suburbs', jsonb_build_array('Rwvale'), 'stamp', stamp), 'rw-net-16');
  code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rw-2', null);
  j := public.report_public_text_open(code, 'rw-net-16'); tk := j->>'token'; j2 := public.report_public_report(tk, 'rw-net-16');
  CHECK(j->>'open' = 'false' and j2->>'limited' = 'true' and not (j2 ? 'rows'), 'behind the wall until an email is given');
  j2 := public.report_public_text_email(tk, 'rw-net-16', 'rw-texter@example.com'); mt := j2->>'token'; j3 := public.report_public_report(tk, 'rw-net-16'); select * into s from public.report_signups where email_ask = 'rw-texter@example.com';
  CHECK(j2->>'now' = 'true' and j2->>'send' = 'true' and jsonb_array_length(j3->'rows') > 0 and j3->'mail'->>'to' = 'rw-texter@example.com' and j3->'texts'->>'mobile' = '029 9999 9720' and s.email is null, 'given: the whole report, at once');
  update public.report_signups set email_asked_at = now() - interval '40 days' where id = s.id; perform public.report_signup_guard(public.offer_net('rw-net-x'), null, stamp, false);
  CHECK((select email_ask is not null from public.report_signups where id = s.id) and public.report_public_report(mt, 'rw-net-17')->>'ok' = 'true', 'its link does not stop after 30 days');
  CHECK((select email = 'rw-texter@example.com' from public.report_signups where id = s.id) and exists (select 1 from public.crm_contact_methods where contact_id = s.contact_id and value_norm = 'rw-texter@example.com'), 'on the same person and lead');

  -- ── the robot guard, the limits and the clean-up ──
  select count(*) into n from public.report_signups;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwbot', 'email', 'rw-bot@example.com', 'stamp', stamp), 'rw-net-18', true);
  CHECK(j->>'reason' = 'spam' and (select count(*) from public.report_signups) = n, 'a robot: nothing kept');
  REFUSED(perform public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwbad', 'email', 'a@b', 'stamp', stamp), 'rw-net-19'), 'Please check your email address', 'a bad email');
  for n in 1 .. 4 loop j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwcap', 'email', 'rw-cap@example.com', 'stamp', stamp), 'rw-net-2' || n); end loop;
  CHECK(j->>'ok' = 'true' and j->>'send' = 'false' and j->>'reason' = 'already_sent' and length(j->>'phone') = 43 and public.report_public_report(j->>'phone', 'rw-net-24')->>'ok' = 'true', 'a fourth email a day to one address is not sent; the report still opens');
  for n in 1 .. 6 loop j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwnet', 'email', 'rw-net' || n || '@example.com', 'stamp', stamp), 'rw-net-30'); end loop; CHECK(j->>'reason' = 'busy_network', 'five sign-ups in ten minutes from one place');
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwgone', 'email', 'rw-old@example.com', 'stamp', stamp), 'rw-net-31');
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwstay', 'email', 'rw-old@example.com', 'stamp', stamp), 'rw-net-32');
  update public.report_signups set created_at = now() - interval '31 days', last_opened_at = case when last_name = 'Rwstay' then now() - interval '29 days' end where last_name in ('Rwgone', 'Rwstay');
  perform public.report_signup_guard(public.offer_net('rw-net-x'), null, stamp, false);
  CHECK(not exists (select 1 from public.report_signups where last_name = 'Rwgone') and exists (select 1 from public.report_signups where last_name = 'Rwstay') and exists (select 1 from public.report_signups where email = 'rw-old@example.com'), 'a repeat not visited for 30 days goes; one visited stays, and so does the sign-up itself');
  CHECK(public.report_public_report(j->>'phone', 'rw-net-31')->>'reason' = 'closed', 'its code then opens nothing');

  -- ── what the table itself refuses ──
  REFUSED(insert into public.report_signups (token_hash, first_name, last_name, via, net_hash) values (repeat('a', 64), 'Rwtest', 'Rwnone', 'online', repeat('b', 64)), 'report_signups_reach_check', 'a form sign-up with no email at all');
  REFUSED(update public.report_signups set lead_id = lid where last_name = 'Rwstay', 'report_signups_instant_check', 'a repeat with a lead');
  REFUSED(perform public.report_signup_join((select id from public.report_signups where last_name = 'Rwstay')), 'A repeat has no lead', 'joining a repeat');

  out := case when bad = 0 then 'all ' || good || ' checks passed' else 'PROBLEMS: ' || bad || ' of ' || (good + bad) end || E'\n' || out;
  raise exception 'ROLLBACK %', out;
end $t$;
