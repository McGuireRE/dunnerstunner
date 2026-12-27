-- Rollback test for migration 110 (tests/report-ways-in-rollback.js puts the migration inside the block). One statement applies it, runs the
-- checks and then raises, which undoes it all: nothing is kept. Lower case reads as expected; CAPITALS mean something was wrong; the first line
-- counts them. Everything it adds is invented (people named Rwtest, emails at example.com, suburbs Rwvale and Rwhill, mobiles 029 9999 97xx).
-- Texting is on inside the block only; nothing is texted or emailed (the database only hands them to the door, which never sees these). On live:
-- at a quiet time, away from 10am and from each quarter hour, as 078's. It waits at most 3 seconds for any lock, then stops with nothing done.
do $t$
declare out text := ''; good int := 0; bad int := 0; j jsonb; j2 jsonb; j3 jsonb; r record; s public.report_signups; s2 public.report_signups; s3 public.report_signups; l public.leads; l2 public.leads; c public.crm_contacts; pl public.person_links; q public.report_texts;
  today date := (now() at time zone 'Pacific/Auckland')::date; stamp text; tk text; tk2 text; mt text; lt text; snap text; cid uuid; lid uuid; n int; code text;
  mine text[] := array['report_public_signup', 'report_signup_guard', 'report_signup_wall', 'report_signup_join', 'report_email_proven', 'report_public_report', 'report_public_report_kept', 'report_public_more', 'report_public_texts', 'report_texts_shown',
    'report_texts_page', 'report_public_text_open', 'report_text_proven', 'report_public_text_email', 'report_public_mailed', 'agent_report_signups', 'agent_report_follow', 'agent_report_moves'];
  helpers text[] := array['report_tag_reader', 'report_signup_known', 'report_phone_only', 'report_texts_hidden', 'report_held', 'report_more_mask', 'report_signup_own', 'report_known_note', 'report_known_step', 'report_phone_code', 'report_mail_code',
    'report_call_now', 'report_email_typed', 'report_phone_apart', 'report_phone_back', 'report_repeat_own', 'report_repeat_fresh'];
  doors text[] := array['report_public_open_from', 'report_public_photos_from', 'report_public_notice'];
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
  select md5(coalesce(string_agg((to_jsonb(x) - array['instant_at', 'repeat_of', 'mail_gave', 'code_id', 'mail_id'])::text, '|' order by x.id), '')) into rows_after from public.report_signups x;
  CHECK(others_before = others_after, 'no other function changed');
  CHECK(meta_before = meta_after, 'the changed ones keep their owner, grants and security');
  CHECK(trg_before = trg_after, 'no trigger or policy changed');
  CHECK(rows_before = rows_after and not exists (select 1 from public.report_signups where instant_at is not null or repeat_of is not null or mail_gave <> '{}' or code_id is not null or mail_id is not null), 'every sign-up from before is as it was');
  CHECK((select count(*) = 3 and bool_and(has_function_privilege('service_role', p.oid, 'execute')) and not bool_or(has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (doors)), 'the three for the door are the service role''s only');
  CHECK((select count(*) = cardinality(helpers) and not bool_or(has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('service_role', p.oid, 'execute')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (helpers)), 'nobody can call the small ones');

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
  CHECK(j->'more' = '{"address": false, "timing": "soon", "call": false, "consent": false, "wants": false, "off": false, "email": false}'::jsonb and j->'texts'->>'state' = 'none' and j::text !~ '9701|Rwhome', 'the phone that typed the email is told none of it, only what it said itself');
  CHECK(j->'mail' = '{"to": "rw-new@example.com", "failed": false}'::jsonb and not (j ? 'notice'), 'nor that the link was opened');
  select * into s2 from public.report_signups where token_hash = public.report_token_hash(tk);
  CHECK(s2.id <> s.id and s2.repeat_of = s.id and s2.lead_id is null and s2.contact_id is null, 'it is a repeat now, with a row of its own');
  j := public.report_public_texts(tk, 'rw-net-1', '{"stop": true}'); CHECK(j->>'ok' = 'true' and position('9701' in j::text) = 0 and (select status = 'waiting' from public.report_texts where signup_id = s.id), 'it cannot stop their texts');
  j := public.report_public_texts(tk, 'rw-net-1', '{"call": true}'); CHECK(j->'mobile' = 'null'::jsonb and position('9701' in j::text) = 0, 'nor learn the number by asking for a call');
  j := public.report_public_texts(tk, 'rw-net-1', '{"suburbs": ["Rwhill"], "mobile": "029 9999 9702"}');
  CHECK(j->>'ok' = 'true' and (select mobile_e164 = '+642999999701' and suburbs = '{Rwvale}' from public.report_texts where signup_id = s.id) and (select mobile_e164 = '+642999999702' from public.report_texts where signup_id = s2.id), 'nor change them: its own are its own');
  j := public.report_public_more(tk, 'rw-net-1', '{"consent": true, "timing": "watching"}'); CHECK(j->'more'->>'timing' = 'watching' and j->'more'->>'consent' = 'false' and j->'more'->>'address' = 'false' and not (select consent from public.report_signups where id = s2.id), 'and it cannot say yes to the market update for them');
  code := substring(lt from '\?s=([A-Za-z0-9_-]{12}) '); perform public.text_log_result((select id from public.text_log where ref_kind = 'report_texts' and to_norm = '+642999999701'), 'rw-1', null);
  j := public.report_public_text_open(code, 'rw-net-5'); CHECK(j->>'ok' = 'true' and j->>'token' = mt and j->'texts'->>'mobile' = '029 9999 9701' and j->'texts'->>'state' = 'on', 'their text''s link opens with their own code');
  CHECK((select count(*) = 1 from public.crm_contact_methods where contact_id = c.id and kind = 'mobile' and value_norm = '02999999701'), 'and the checked number goes on their record');
  j := public.report_public_report(tk, 'rw-net-1'); CHECK(j->'texts'->>'mobile' = '029 9999 9702' and position('9701' in j::text) = 0, 'the phone still hears nothing');

  -- ── a phone that opens its own emailed link sees everything ──
  s3 := null; select * into s3 from public.report_signups where email_ask = 'rw-fresh@example.com'; tk2 := j2->>'phone'; mt := j2->>'token';
  j := public.report_public_texts(tk2, 'rw-net-3', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9704"}');
  CHECK(j->'texts'->>'mobile' = '029 9999 9704' and j->'send' <> 'null'::jsonb, 'the mobile is asked inside the report');
  j := public.report_public_report(mt, 'rw-net-6'); CHECK(j->'texts'->>'state' = 'none' and position('9704' in j::text) = 0, 'the emailed link never shows a mobile typed on the phone');
  CHECK(public.report_public_report(tk2, 'rw-net-3')->'more'->>'email' = 'false' and public.report_public_report(tk2, 'rw-net-3')->'texts'->>'mobile' = '029 9999 9704', 'opened elsewhere, the phone is not told, and keeps its texts');
  j := public.report_public_report_kept(mt, 'rw-net-3', tk2);
  CHECK(j->>'ok' = 'true' and not (j ? 'mine') and not (j ? 'mail') and j->'more'->>'email' = 'true' and j->'texts'->>'mobile' = '029 9999 9704' and j->'texts'->>'state' = 'waiting', 'opened on the phone itself later: the emailed link has its texts from then on');
  j := public.report_public_texts(mt, 'rw-net-3', '{"suburbs": ["Rwvale", "Rwhill"]}');
  CHECK(j->>'ok' = 'true' and j->'send' = 'null'::jsonb and j->'texts'->'suburbs' = '["Rwvale", "Rwhill"]'::jsonb and (select count(*) = 1 from public.report_texts where mobile_e164 = '+642999999704'), 'and can change them: one request still, and no second text');
  perform public.report_public_more(mt, 'rw-net-3', '{"consent": true}'); CHECK((select consent from public.report_signups where id = s3.id), 'and it may say yes to the market update');
  j := public.report_public_report_kept(tk, 'rw-net-1', tk); CHECK((select not 'same' = any (mail_gave) from public.report_signups where token_hash = public.report_token_hash(tk)), 'the phone''s own code alone proves nothing');
  -- the link opened on the phone that typed the email, first: one row, and both codes see everything
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwsame', 'email', 'rw-same@example.com', 'stamp', stamp), 'rw-net-6'); tk2 := j->>'phone'; mt := j->>'token'; cid := (j->>'id')::uuid;
  perform public.report_public_texts(tk2, 'rw-net-6', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9705"}'); perform public.report_public_more(tk2, 'rw-net-6', '{"timing": "soon"}');
  j := public.report_public_report_kept(mt, 'rw-net-6', tk2); CHECK(j->>'mine' = 'true' and j->'texts'->>'mobile' = '029 9999 9705' and j->'more'->>'timing' = 'soon' and j->'more'->>'email' = 'true' and not (j ? 'mail'), 'opened on that phone first: it keeps its own code, number and answers, and is confirmed');
  j := public.report_public_report(tk2, 'rw-net-6'); CHECK(not (j ? 'mail') and j->'more'->>'email' = 'true' and (select count(*) = 1 from public.report_signups where email_ask = 'rw-same@example.com'), 'and nothing was taken apart');
  CHECK(public.report_public_report(mt, 'rw-net-6b')->'more'->>'timing' = 'soon', 'so the link shows the same on any device');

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

  -- ══ the review's findings (27 December 2026) ══
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  -- 1. a lead Tim has closed: whoever gives the email next is new. First, one never confirmed
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwshut', 'email', 'rw-shut@example.com', 'stamp', stamp), 'rw-net-40'); select * into s from public.report_signups where id = (j->>'id')::uuid;
  j3 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwafter', 'email', 'rw-shut@example.com', 'stamp', stamp), 'rw-net-41');
  perform set_config('request.jwt.claims', agent, true); perform public.agent_lead_close(s.lead_id, 'not_selling', ''); perform set_config('request.jwt.claims', '', true);
  CHECK((select status = 'closed' from public.leads where id = s.lead_id) and (public.report_signup_known('rw-shut@example.com')).id is null, 'closed by Tim: its email is not a known one');
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwowner', 'email', 'rw-shut@example.com', 'stamp', stamp), 'rw-net-42'); select * into s2 from public.report_signups where id = (j2->>'id')::uuid; select * into l2 from public.leads where id = s2.lead_id;
  CHECK(s2.repeat_of is null and s2.contact_id is not null and s2.contact_id <> s.contact_id and l2.status = 'open' and l2.id <> s.lead_id and j2->>'token' <> j->>'token', 'so the owner is new: a sign-up, person, lead and link of their own');
  CHECK((public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwthird', 'email', 'rw-shut@example.com', 'stamp', stamp), 'rw-net-43')->>'token') = j2->>'token', 'and theirs is the one known from then on');
  j3 := public.report_public_more(j3->>'phone', 'rw-net-41', '{"timing": "soon"}'); CHECK(j3->>'ok' = 'true' and (select repeat_of = s2.id from public.report_signups where last_name = 'Rwafter') and (select notes like '%as Rwtest Rwafter. It is thinking of moving in the next 6 months.' from public.leads where id = l2.id), 'a repeat of the closed one goes to the open one with what it gives next');
  perform public.report_public_report(j2->>'token', 'rw-net-44'); select * into s2 from public.report_signups where id = s2.id; CHECK(s2.email = 'rw-shut@example.com' and s2.email_proven_at is not null and not ('tell' = any (s2.mail_gave)), 'they confirm it on their own lead');
  -- the closed one's own link, opened after all: it works, Tim hears once, and the lead stays closed
  j3 := public.report_public_report(j->>'token', 'rw-net-45'); select * into s from public.report_signups where id = s.id;
  CHECK(j3->>'ok' = 'true' and jsonb_array_length(j3->'rows') > 0 and j3->>'notice' = 'true' and s.email is null and s.email_proven_at is not null and public.report_signup_email(s) = 'rw-shut@example.com', 'the older link still works, with one confirmed address on each');
  CHECK((select status = 'closed' and said like '%Confirmed their email: rw-shut@example.com.' from public.leads where id = s.lead_id), 'the lead stays closed, and says so');
  j3 := public.report_public_notice(j->>'token'); CHECK(jsonb_array_length(j3) = 1 and j3->0->>'id' = s.id::text and j3->0->>'name' = 'Rwtest Rwshut' and j3->0->>'email' = 'rw-shut@example.com' and j3->0->>'lead_id' = s.lead_id::text, 'Tim is told who, and which lead');
  perform public.report_public_mailed(s.id, 'closed', 'no'); CHECK(jsonb_array_length(public.report_public_notice(j->>'token')) = 1, 'an email that did not go is tried again');
  perform public.report_public_mailed(s.id, 'closed', null); CHECK(jsonb_array_length(public.report_public_notice(j->>'token')) = 0 and not (public.report_public_report(j->>'token', 'rw-net-45') ? 'notice'), 'and only once when it did');
  -- then one confirmed, then closed: two sign-ups with the one email, and the table's own rule on it
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwpast', 'email', 'rw-past@example.com', 'stamp', stamp), 'rw-net-46'); perform public.report_public_report(j->>'token', 'rw-net-46'); select * into s from public.report_signups where id = (j->>'id')::uuid;
  update public.leads set status = 'closed', closed_at = now(), closed_reason = 'other' where id = s.lead_id;
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwpresent', 'email', 'rw-past@example.com', 'stamp', stamp), 'rw-net-47'); select * into s2 from public.report_signups where id = (j2->>'id')::uuid;
  CHECK(s.email = 'rw-past@example.com' and s2.repeat_of is null and s2.lead_id is not null and s2.lead_id <> s.lead_id, 'a confirmed one, closed: the same');
  j3 := public.report_public_report(j2->>'token', 'rw-net-48'); select * into s2 from public.report_signups where id = s2.id; select * into pl from public.person_links where source = 'lead' and source_id = s2.lead_id;
  CHECK(j3->>'ok' = 'true' and s2.email is null and s2.email_proven_at is not null and public.report_signup_email(s2) = 'rw-past@example.com' and j3->'more'->>'email' = 'true' and exists (select 1 from public.crm_contact_methods where contact_id = s2.contact_id and value_norm = 'rw-past@example.com'), 'both confirmed, though only one row may hold the address');
  CHECK(pl.doubt like 'Same email as %' and pl.doubt_contact_id = s.contact_id, 'and Tim is asked: Same person?');
  CHECK(public.report_public_report(j->>'token', 'rw-net-46')->>'ok' = 'true' and (public.report_signup_known('rw-past@example.com')).id = s2.id, 'the first link goes on working');
  perform public.report_public_more(j2->>'token', 'rw-net-48', '{"consent": true}'); CHECK((select consent from public.report_signups where id = s2.id), 'and the second may say yes to the market update');
  update public.leads set became_file_at = now() where id = s2.lead_id; CHECK((public.report_signup_known('rw-past@example.com')).id = s2.id, 'a lead that became a file, still open, counts');
  -- a phone that signed up as a repeat, whose known lead Tim then closes: a sign-up of its own with the next thing it gives, never kept nowhere
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwfirst', 'email', 'rw-late2@example.com', 'stamp', stamp), 'rw-net-49'); j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwlater', 'email', 'rw-late2@example.com', 'stamp', stamp), 'rw-net-50');
  update public.leads set status = 'closed', closed_at = now(), closed_reason = 'other' where id = (select lead_id from public.report_signups where id = (j->>'id')::uuid);
  j3 := public.report_public_more(j2->>'phone', 'rw-net-50', '{"timing": "year", "call": true}'); select * into s2 from public.report_signups where id = (j2->>'id')::uuid; select * into l2 from public.leads where id = s2.lead_id;
  CHECK(j3->>'ok' = 'true' and s2.repeat_of is null and l2.status = 'open' and l2.said like '%Thinking of moving: in 6 to 12 months.%Asked Tim to call them.%' and exists (select 1 from public.crm_tasks where lead_id = l2.id and done_at is null and due_at <= now()) and j3->'person'->>'step' = 'true' and j3->'person'->'repeat' is null, 'a repeat whose lead was closed since: a lead of its own, with what it gave');
  j3 := public.report_public_report_kept(j->>'token', 'rw-net-50', j2->>'phone'); CHECK(j3->>'mine' = 'true' and j3->'more'->>'email' = 'true' and j3->'more'->>'timing' = 'year' and (select email_proven_at is not null and mail_gave && array['same'] from public.report_signups where id = s2.id), 'and the link already in its inbox confirms it');

  -- 2. once the owner has confirmed from elsewhere, the phone that typed the email changes nothing of theirs
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwtyper', 'email', 'rw-own@example.com', 'stamp', stamp), 'rw-net-51'); tk := j->>'phone'; mt := j->>'token';
  j2 := public.report_public_texts(tk, 'rw-net-51', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9730"}'); lt := j2->'send'->>'body'; perform public.text_log_result((j2->'send'->>'log_id')::uuid, 'rw-4', null);
  perform public.report_public_report(mt, 'rw-net-52'); select * into s from public.report_signups where id = (j->>'id')::uuid; select * into l from public.leads where id = s.lead_id;
  select md5((select to_jsonb(x)::text from public.crm_contacts x where x.id = s.contact_id) || (select coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '') from public.crm_contact_methods x where x.contact_id = s.contact_id) || (select coalesce(string_agg(to_jsonb(x)::text, '|'), '') from public.crm_property_links x where x.contact_id = s.contact_id)
    || (select (to_jsonb(x) - array['notes', 'updated_at'])::text from public.leads x where x.id = l.id) || (select to_jsonb(x)::text from public.report_signups x where x.id = s.id)) into snap;
  j2 := public.report_public_texts(tk, 'rw-net-51', '{"call": true, "mobile": "029 9999 9731"}'); j3 := public.report_public_more(tk, 'rw-net-51', '{"address": "8 Rwtyper Road, Rwvale", "timing": "soon", "own": "here", "call": true}');
  code := substring(lt from '\?s=([A-Za-z0-9_-]{12}) '); j2 := public.report_public_text_open(code, 'rw-net-51');
  CHECK(j3->>'ok' = 'true' and j2->>'ok' = 'true' and j2->>'token' = tk and j2->'texts'->>'state' = 'on', 'the phone is answered as before, and its text''s link checks its number');
  CHECK(snap = (select md5((select to_jsonb(x)::text from public.crm_contacts x where x.id = s.contact_id) || (select coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '') from public.crm_contact_methods x where x.contact_id = s.contact_id) || (select coalesce(string_agg(to_jsonb(x)::text, '|'), '') from public.crm_property_links x where x.contact_id = s.contact_id)
    || (select (to_jsonb(x) - array['notes', 'updated_at'])::text from public.leads x where x.id = l.id) || (select to_jsonb(x)::text from public.report_signups x where x.id = s.id))), 'the confirmed person, their homes and numbers, the lead and the sign-up are as they were');
  CHECK((select notes like '%not confirmed: %It gave the address 8 Rwtyper Road, Rwvale, is thinking of moving in the next 6 months, owns a home in Dunedin, asked Tim to call them.%' and notes like '%It gave the mobile 029 9999 9730, checked by text.%' from public.leads where id = l.id), 'what it gave is in the notes, not confirmed');
  perform public.report_texts_run(); CHECK(not exists (select 1 from public.crm_contact_methods where contact_id = s.contact_id and value_norm in ('02999999730', '02999999731')), 'and the morning''s run puts its number on nobody');
  j3 := public.report_public_report(mt, 'rw-net-52'); CHECK(j3->'more'->>'address' = 'false' and j3->'more'->'timing' = 'null'::jsonb and j3->'more'->>'call' = 'false' and j3->'texts'->>'state' = 'none' and j3::text !~ '973[01]|Rwtyper Road', 'the owner''s own report has none of it');
  j3 := public.report_public_texts(mt, 'rw-net-52', '{"call": true, "mobile": "029 9999 9732"}'); j3 := public.report_public_more(mt, 'rw-net-52', '{"call": true, "address": "2 Rwowner Street, Rwvale"}');
  CHECK(j3->>'call_new' = 'true' and j3->'person'->>'email' = 'rw-own@example.com' and j3->'more'->>'address' = 'true' and (select kind = 'seller' from public.leads where id = l.id), 'and the owner''s own answers count as any confirmed person''s');
  -- what the phone gave before the email was confirmed: Tim keeps it, the owner is not shown it
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwbefore', 'email', 'rw-before@example.com', 'stamp', stamp), 'rw-net-53'); perform public.report_public_more(j->>'phone', 'rw-net-53', '{"address": "6 Rwbefore Road, Rwvale", "timing": "year", "call": true}');
  j2 := public.report_public_report(j->>'token', 'rw-net-54'); CHECK(j2->'more'->>'address' = 'false' and j2->'more'->'timing' = 'null'::jsonb and j2->'more'->>'call' = 'false' and (select address <> '' and timing = 'year' from public.report_signups where id = (j->>'id')::uuid), 'nor what the phone gave before');
  j2 := public.report_public_report(j->>'phone', 'rw-net-53'); CHECK(j2->'more'->>'address' = 'true' and j2->'more'->>'timing' = 'year' and j2->'more'->>'call' = 'true', 'the phone still sees its own');
  j2 := public.report_public_more(j->>'token', 'rw-net-54', '{"call": true, "timing": "year"}'); CHECK(j2->>'call_new' = 'true' and j2->'more'->>'timing' = 'year' and j2->'more'->>'call' = 'true', 'and when the owner asks for a call too, Tim is told');

  -- 3. a call from a phone that is not confirmed is on Needs you, and nothing is ever said to be kept that wasn't
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwcall', 'email', 'rw-call@example.com', 'stamp', stamp), 'rw-net-55'); select * into s from public.report_signups where id = (j->>'id')::uuid;
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwpat', 'last_name', 'Rwcaller', 'email', 'rw-call@example.com', 'stamp', stamp), 'rw-net-56'); tk2 := j2->>'phone';
  update public.leads set notes = repeat('x', 15001) where id = s.lead_id;
  perform public.report_public_texts(tk2, 'rw-net-56', '{"call": true, "mobile": "029 9999 9740"}'); j3 := public.report_public_more(tk2, 'rw-net-56', '{"call": true, "address": "4 Rwcall Road, Rwvale"}');
  CHECK((select title = 'Call Rwtest. Another phone asked for a call too, not confirmed: Rwpat Rwcaller' and due_at <= now() and source = 'report_trail:1' from public.crm_tasks where lead_id = s.lead_id and done_at is null), 'the follow-up already there comes forward, says it is not confirmed, and is still the follow-up');
  CHECK(j3->>'ok' = 'true' and j3->>'call_new' = 'true' and j3->'person'->>'step' = 'true' and j3->'person'->>'noted' = 'false' and (select length(notes) = 15001 from public.leads where id = s.lead_id), 'no room in the notes: the step says so all the same');
  perform public.report_public_mailed((j2->>'id')::uuid, 'call', 'the sender said no');
  perform set_config('request.jwt.claims', agent, true); j3 := public.agent_report_signups(s.lead_id); perform set_config('request.jwt.claims', '', true);
  CHECK(jsonb_array_length(j3) = 2 and j3->0->>'another' = 'false' and j3->1->>'another' = 'true' and j3->1->>'last_name' = 'Rwcaller' and j3->1->>'address' = '4 Rwcall Road, Rwvale' and j3->1->>'call_mail_error' = 'the sender said no' and j3->1->'texts'->'call'->>'mobile' = '029 9999 9740' and j3->1->>'email_typed' = 'rw-call@example.com', 'and Tim sees what it gave, and that the email to him failed, on the lead');
  j3 := public.report_public_more(tk2, 'rw-net-56', '{"call": true}'); CHECK(not (j3 ? 'call_new') and j3->'more'->>'call' = 'true', 'asked once');
  update public.crm_tasks set done_at = now() where lead_id = s.lead_id and done_at is null; j3 := public.report_public_report(tk2, 'rw-net-56'); CHECK(j3->'more'->>'call' = 'false', 'done by Tim: it may ask again');
  update public.crm_tasks set title = 'Tim''s own words', due_at = now() + interval '5 days', done_at = null, source = 'lead' where id = (select id from public.crm_tasks where lead_id = s.lead_id limit 1); update public.report_signups set call_asked_at = now() - interval '20 days' where id = (j2->>'id')::uuid;
  perform public.report_public_more(tk2, 'rw-net-56', '{"call": true}'); CHECK((select title = 'Tim''s own words' and due_at <= now() from public.crm_tasks where lead_id = s.lead_id and done_at is null), 'Tim''s own step keeps his words and comes forward');
  update public.crm_tasks set done_at = now() where lead_id = s.lead_id and done_at is null; update public.report_signups set call_asked_at = now() - interval '20 days' where id = (j2->>'id')::uuid; update public.crm_tasks set created_at = now() - interval '30 days', done_at = now() - interval '29 days' where lead_id = s.lead_id;
  perform public.report_public_more(tk2, 'rw-net-56', '{"call": true}'); CHECK((select title = 'Call Rwpat Rwcaller: asked on another phone, not confirmed' and due_at <= now() from public.crm_tasks where lead_id = s.lead_id and done_at is null), 'with no step there, one is made');
  update public.crm_tasks set done_at = now() - interval '1 day', created_at = now() - interval '30 days' where lead_id = s.lead_id; update public.leads set became_file_at = now() where id = s.lead_id; update public.report_signups set call_asked_at = now() - interval '20 days' where id = (j2->>'id')::uuid;
  j3 := public.report_public_more(tk2, 'rw-net-56', '{"call": true}'); CHECK(j3->>'call_new' = 'true' and j3->'person'->>'step' = 'false' and not exists (select 1 from public.crm_tasks where lead_id = s.lead_id and done_at is null), 'a lead that is a file gets no step, and Tim''s email is told so');

  -- 4. the sale texts of another phone: Tim sees and stops them, and they go on their report once it is shown to be theirs
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwtext', 'email', 'rw-text@example.com', 'stamp', stamp), 'rw-net-57'); select * into s from public.report_signups where id = (j->>'id')::uuid; mt := j->>'token';
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwtext', 'email', 'rw-text@example.com', 'stamp', stamp), 'rw-net-58'); tk2 := j2->>'phone';
  perform set_config('request.jwt.claims', agent, true); CHECK(jsonb_array_length(public.agent_report_signups(s.lead_id)) = 1, 'another phone that gave nothing is not listed'); perform set_config('request.jwt.claims', '', true);
  j3 := public.report_public_texts(tk2, 'rw-net-58', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9750"}'); code := substring(j3->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '); perform public.text_log_result((j3->'send'->>'log_id')::uuid, 'rw-5', null);
  perform set_config('request.jwt.claims', agent, true); j3 := public.agent_report_signups(s.lead_id); CHECK(j3->1->>'another' = 'true' and j3->1->'texts'->>'status' = 'waiting', 'texts asked for: on the known lead, for Tim'); perform set_config('request.jwt.claims', '', true);
  perform public.report_public_text_open(code, 'rw-net-58');
  perform set_config('request.jwt.claims', agent, true); j3 := public.agent_report_text_stop((j2->>'id')::uuid); CHECK(j3->>'stopped' = '1' and (select status = 'stopped' from public.report_texts where signup_id = (j2->>'id')::uuid), 'Tim can stop them');
  j3 := public.agent_report_signups(s.lead_id)->1; j3 := public.agent_report_text_start((j2->>'id')::uuid, j3->'texts'->>'stop_mark'); CHECK(j3->>'ok' = 'true' and (select status = 'checked' from public.report_texts where signup_id = (j2->>'id')::uuid), 'and turn them back on'); perform set_config('request.jwt.claims', '', true);
  j3 := public.report_public_report_kept(mt, 'rw-net-58', tk2); CHECK(j3->'texts'->>'state' = 'on' and j3->'texts'->>'mobile' = '029 9999 9750' and not (j3 ? 'mine') and j3->'more'->>'email' = 'true', 'opened on that phone: their report says the texts are on');
  CHECK(public.report_public_report(mt, 'rw-net-59')->'texts'->>'state' = 'on' and (select count(*) = 1 from public.report_texts where mobile_e164 = '+642999999750' and signup_id = s.id), 'on any device, as the one request');
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values ('Rwvale', today - 1, 655000, 'other', '22 Rwexample Street', 12, clock_timestamp()); update public.report_texts set seen_to = now() - interval '1 hour', last_text_at = now() - interval '1 day' where mobile_e164 = '+642999999750'; delete from public.report_cache where id = 1; perform public.report_cache_fresh(); update public.report_cache set built_at = clock_timestamp() where id = 1;
  j3 := public.report_texts_run(); CHECK((select count(*) = 1 from jsonb_array_elements(j3->'texts') e where e->>'to' = '+642999999750') and exists (select 1 from public.crm_contact_methods where contact_id = s.contact_id and value_norm = '02999999750'), 'one text about a sale, and the number is on their record now it is theirs');
  -- both had texts on the one number
  update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwtwice', 'email', 'rw-twice@example.com', 'stamp', stamp), 'rw-net-60'); select * into s from public.report_signups where id = (j->>'id')::uuid; mt := j->>'token';
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwtwice', 'email', 'rw-twice@example.com', 'stamp', stamp), 'rw-net-61'); tk2 := j2->>'phone'; perform public.report_public_report(mt, 'rw-net-62');
  j3 := public.report_public_texts(mt, 'rw-net-62', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9751"}'); update public.text_log set status = 'sent', sent_at = now(), created_at = created_at - interval '3 days' where to_norm = '+642999999751';
  j3 := public.report_public_texts(tk2, 'rw-net-61', '{"suburbs": ["Rwhill"], "mobile": "029 9999 9751"}'); code := substring(j3->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '); perform public.text_log_result((j3->'send'->>'log_id')::uuid, 'rw-6', null); perform public.report_public_text_open(code, 'rw-net-61');
  j3 := public.report_public_report_kept(mt, 'rw-net-61', tk2); CHECK(j3->'texts'->>'state' = 'on' and j3->'texts'->'suburbs' = '["Rwvale", "Rwhill"]'::jsonb and (select count(*) = 1 from public.report_texts where mobile_e164 = '+642999999751') and (select count(*) = 2 from public.text_log x join public.report_texts y on y.id = x.ref_id where x.to_norm = '+642999999751'), 'both had texts on one number: one request, both suburbs, every text sent still listed');
  CHECK(public.report_public_text_open(code, 'rw-net-61')->>'token' = mt, 'and the link in that text opens their report');
  -- two numbers can't be one request: the phone keeps its own
  j3 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwtwice', 'email', 'rw-twice@example.com', 'stamp', stamp), 'rw-net-63'); tk := j3->>'phone'; perform public.report_public_texts(tk, 'rw-net-63', '{"suburbs": ["Rwhill"], "mobile": "029 9999 9752"}');
  j3 := public.report_public_report_kept(mt, 'rw-net-63', tk); CHECK(j3->>'mine' = 'true' and j3->'texts'->>'mobile' = '029 9999 9752' and not (j3 ? 'mail') and public.report_public_report(mt, 'rw-net-62')->'texts'->>'mobile' = '029 9999 9751' and public.report_public_texts(tk, 'rw-net-63', '{"stop": true}')->'texts'->>'state' = 'stopped', 'two numbers: that phone keeps its own code, and can still change its texts');

  -- 5. "Use a different email" on the first phone, when others gave the same one since
  delete from public.offer_hits where kind like 'report%';
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwone', 'email', 'rw-share@example.com', 'stamp', stamp), 'rw-net-64'); j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwtwo', 'email', 'rw-share@example.com', 'stamp', stamp), 'rw-net-65'); j3 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwthree', 'email', 'rw-share@example.com', 'stamp', stamp), 'rw-net-66');
  update public.report_signups set created_at = created_at + interval '1 second' where last_name = 'Rwthree'; mt := j->>'token'; CHECK(j2->>'token' = mt and j3->>'token' = mt, 'three phones, one email, one link');
  j := public.report_public_text_email(j->>'phone', 'rw-net-64', 'rw-moved@example.com'); select * into s from public.report_signups where last_name = 'Rwone'; select * into s2 from public.report_signups where last_name = 'Rwtwo'; select * into s3 from public.report_signups where last_name = 'Rwthree';
  CHECK(j->>'now' = 'true' and j->>'token' <> mt and s.email_ask = 'rw-moved@example.com' and s2.repeat_of is null and s2.lead_id is not null and s2.lead_id <> s.lead_id and s2.contact_id <> s.contact_id and s3.repeat_of = s2.id, 'the first leaves the email: the second phone has a person and lead of its own, the third is its repeat');
  j3 := public.report_public_report(mt, 'rw-net-67'); CHECK(j3->>'ok' = 'true' and j3->>'first_name' = 'Rwtest' and (select email = 'rw-share@example.com' from public.report_signups where id = s2.id) and (select email is null and email_proven_at is null from public.report_signups where id = s.id), 'the links already sent open the second one''s report, never the first''s');
  CHECK(public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwfour', 'email', 'rw-share@example.com', 'stamp', stamp), 'rw-net-68')->>'token' = mt, 'and that is the link sent to that email from then on');
  j3 := public.report_public_text_email((select public.report_phone_code(x) from public.report_signups x where x.id = s.id), 'rw-net-64', 'rw-share@example.com'); select * into s from public.report_signups where id = s.id;
  CHECK(j3->>'now' = 'true' and j3->>'token' <> mt and s.repeat_of is null and public.report_public_report(j3->>'token', 'rw-net-69')->>'ok' = 'true' and public.report_public_report(mt, 'rw-net-67')->>'ok' = 'true' and (select email = 'rw-share@example.com' from public.report_signups where id = s2.id), 'back to it again: a link of its own, and theirs still opens theirs');
  CHECK((select count(email_token_hash) = count(distinct email_token_hash) and count(token_hash) = count(distinct token_hash) from public.report_signups), 'no two rows share a code');

  -- 6. the phone can't tell when the emailed link is opened: the form's sign-up, and a sale texts' one
  delete from public.offer_hits where kind like 'report%';
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwtell', 'email', 'rw-tell@example.com', 'stamp', stamp), 'rw-net-70'); tk := j->>'phone'; mt := j->>'token'; perform public.report_public_more(tk, 'rw-net-70', '{"timing": "soon", "call": true}');
  j2 := public.report_public_report(tk, 'rw-net-70'); j3 := public.report_public_text_email(tk, 'rw-net-70', 'rw-tell@example.com'); perform public.report_public_report(mt, 'rw-net-71');
  CHECK(j2 - 'look' = public.report_public_report(tk, 'rw-net-70') - 'look', 'the form: its report reads the same before and after');
  j := public.report_public_text_email(tk, 'rw-net-70', 'rw-tell@example.com'); CHECK(j - 'id' = j3 - 'id' and j->>'token' = mt, '"Send it again" answers the same, and sends the same link');
  j := public.report_public_text_email(tk, 'rw-net-70', 'rw-tell@example.com'); j := public.report_public_text_email(tk, 'rw-net-70', 'rw-tell@example.com'); CHECK(j->>'reason' = 'too_many_emails', 'and three a day are three a day, before and after together');
  update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwmob', 'mobile', '029 9999 9760', 'suburbs', jsonb_build_array('Rwvale'), 'stamp', stamp), 'rw-net-72'); code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rw-7', null);
  tk := public.report_public_text_open(code, 'rw-net-72')->>'token'; j3 := public.report_public_text_email(tk, 'rw-net-72', 'rw-mob@example.com'); mt := j3->>'token'; j2 := public.report_public_report(tk, 'rw-net-72'); perform public.report_public_report(mt, 'rw-net-73');
  CHECK((select email_proven_at is not null and repeat_of is null and token_hash = public.report_token_hash(tk) and mobile is not null from public.report_signups where last_name = 'Rwmob'), 'a sale texts'' sign-up stays one: its number was checked');
  CHECK(j2 - 'look' = public.report_public_report(tk, 'rw-net-72') - 'look' and j2 ? 'mail' and public.report_public_text_email(tk, 'rw-net-72', 'rw-mob@example.com') - 'id' = j3 - 'id', 'and its phone sees and is answered the same too');
  select * into s from public.report_signups where last_name = 'Rwmob'; j := public.report_public_text_email(tk, 'rw-net-72', 'rw-mob2@example.com'); select * into s2 from public.report_signups where token_hash = public.report_token_hash(tk);
  CHECK(j->>'now' = 'true' and s2.id <> s.id and s2.lead_id is not null and s2.lead_id <> s.lead_id and s2.email_ask = 'rw-mob2@example.com' and public.report_public_report(mt, 'rw-net-73')->>'ok' = 'true' and (select mobile_e164 = '+642999999760' from public.report_texts where signup_id = s2.id), 'a different email after that: the phone and its texts go on by themselves, and the confirmed one keeps its link');

  -- 8. two goals joined, one sign-up confirmed: "Email not confirmed" only for an email that isn't
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwjoina', 'email', 'rw-goal@example.com', 'stamp', stamp), 'rw-net-74'); update public.leads set status = 'closed', closed_at = now(), closed_reason = 'other' where id = (select lead_id from public.report_signups where id = (j->>'id')::uuid);
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwjoinb', 'email', 'rw-goal@example.com', 'stamp', stamp), 'rw-net-75'); perform public.report_public_report(j2->>'token', 'rw-net-76'); select * into s2 from public.report_signups where id = (j2->>'id')::uuid;
  update public.report_signups set lead_id = s2.lead_id where id = (j->>'id')::uuid; perform set_config('request.jwt.claims', agent, true);
  CHECK((select count(*) = 2 and count(e->>'email_typed') = 0 from jsonb_array_elements(public.agent_report_follow()) e where e->>'lead_id' = s2.lead_id::text) and (select count(e->>'email_typed') = 0 from jsonb_array_elements(public.agent_report_signups(s2.lead_id)) e where e->>'another' = 'false'), 'the same email confirmed on the other one: nothing says it is not');
  CHECK((select array_agg(e->>'email_elsewhere') from jsonb_array_elements(public.agent_report_signups(s2.lead_id)) e where e->>'email_elsewhere' is not null) = array['rw-goal@example.com'], 'and the lead page can say where it is confirmed');
  update public.report_signups set email_ask = 'rw-goal2@example.com' where id = (j->>'id')::uuid; CHECK((select count(e->>'email_typed') = 1 from jsonb_array_elements(public.agent_report_follow()) e where e->>'lead_id' = s2.lead_id::text), 'an email that really is not confirmed still says so'); perform set_config('request.jwt.claims', '', true);

  -- ── what the table itself refuses ──
  REFUSED(insert into public.report_signups (token_hash, first_name, last_name, via, net_hash) values (repeat('a', 64), 'Rwtest', 'Rwnone', 'online', repeat('b', 64)), 'report_signups_reach_check', 'a form sign-up with no email at all');
  REFUSED(update public.report_signups set lead_id = lid where last_name = 'Rwstay', 'report_signups_instant_check', 'a repeat with a lead');
  REFUSED(perform public.report_signup_join((select id from public.report_signups where last_name = 'Rwstay')), 'A repeat has no lead', 'joining a repeat');

  out := case when bad = 0 then 'all ' || good || ' checks passed' else 'PROBLEMS: ' || bad || ' of ' || (good + bad) end || E'\n' || out;
  raise exception 'ROLLBACK %', out;
end $t$;
