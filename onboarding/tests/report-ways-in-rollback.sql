-- Rollback test for migration 110 (tests/report-ways-in-rollback.js puts the migration inside the block). One statement applies it, runs the
-- checks and then raises, which undoes it all: nothing is kept. Lower case reads as expected; CAPITALS mean something was wrong; the first line
-- counts them. Everything it adds is invented (people named Rwtest, emails at example.com, suburbs Rwvale and Rwhill, mobiles 029 9999 97xx).
-- Texting is on inside the block only; nothing is texted or emailed (the database only hands them to the door, which never sees these). On live:
-- at a quiet time, away from 10am and from each quarter hour, as 078's. It waits at most 3 seconds for any lock, then stops with nothing done.
-- First the ordinary journeys, each ending in one person and one lead with everything on them; then the unfriendly ones.
do $t$
declare out text := ''; good int := 0; bad int := 0; j jsonb; j2 jsonb; j3 jsonb; r record; s public.report_signups; s2 public.report_signups; s3 public.report_signups; l public.leads; l2 public.leads; c public.crm_contacts; pl public.person_links; q public.report_texts;
  today date := (now() at time zone 'Pacific/Auckland')::date; stamp text; tk text; tk2 text; mt text; snap text; cid uuid; lid uuid; n int; tr text[]; ph text[];
  mine text[] := array['report_public_signup', 'report_signup_guard', 'report_signup_wall', 'report_signup_join', 'report_email_proven', 'report_public_report', 'report_public_report_kept', 'report_public_more', 'report_public_texts', 'report_texts_shown',
    'report_texts_page', 'report_public_text_open', 'report_text_proven', 'report_text_page_stopped', 'report_public_text_email', 'report_public_mailed', 'agent_report_signups', 'agent_report_follow', 'agent_report_moves'];
  helpers text[] := array['report_tag_reader', 'report_signup_known', 'report_mail_code', 'report_phone_only', 'report_seen', 'report_texts_hidden', 'report_call_now', 'report_email_typed', 'report_signup_own', 'report_name_key', 'report_other', 'report_joined', 'report_greet', 'report_link_send',
    'report_lead_line', 'report_known_note', 'report_phone_moved', 'report_known_step', 'report_texts_apart', 'report_repeat_join', 'report_texts_row', 'report_texts_rows', 'report_net_full', 'report_net_text', 'report_text_quiet', 'report_text_unsent'];
  doors text[] := array['report_public_open_from', 'report_public_photos_from', 'report_public_notice'];
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  others_before text; others_after text; meta_before text; meta_after text; trg_before text; trg_after text; rows_before text; rows_after text;
begin
  perform set_config('lock_timeout', '3s', true);
  if exists (select 1 from (values __MD5S__) x(n, m) where (select string_agg(md5(p.prosrc), ',') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = x.n) is distinct from x.m) then
    raise exception 'STOPPED: one of the functions is not the body 110 was written from, so nothing was run'; end if;
  if exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (helpers || doors)) then raise exception 'STOPPED: 110 is here already'; end if;
  -- 105's, which goes on before 110 on live (the stand-in may not have it yet)
  if exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'agent_person_signups' and md5(p.prosrc) <> '097fd6a7cfa54fe983bb677d52242752') then raise exception 'agent_person_signups is not the one 110 was written from'; end if;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'agent_person_signups' and p.proname <> all (mine);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (mine);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) || (select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) from pg_policies x) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into rows_before from public.report_signups x;

  __MIGRATION__

  -- ── what it changes, and what it leaves ──
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'agent_person_signups' and p.proname <> all (mine || helpers || doors);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (mine);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) || (select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) from pg_policies x) into trg_after from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg((to_jsonb(x) - array['instant_at', 'repeat_of', 'phone_says', 'texts_row', 'tell_tim'])::text, '|' order by x.id), '')) into rows_after from public.report_signups x;
  CHECK(others_before = others_after, 'no other function changed'); CHECK(has_function_privilege('authenticated', 'public.agent_person_signups(uuid)', 'execute') and not has_function_privilege('anon', 'public.agent_person_signups(uuid)', 'execute'), 'the person page''s own (105): signed-in only');
  CHECK(meta_before = meta_after, 'the changed ones keep their owner, grants and security');
  CHECK(trg_before = trg_after, 'no trigger or policy changed');
  CHECK(rows_before = rows_after and not exists (select 1 from public.report_signups where instant_at is not null or repeat_of is not null or phone_says is not null or texts_row is not null or tell_tim) and not exists (select 1 from public.report_texts where by_mail), 'every sign-up from before is as it was');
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

  -- the shorthands these checks use, in the session's own temporary schema: the form; a sale text's link opened; what Tim sees on a lead; and how a
  -- journey ended: people, leads, sign-ups listed on the lead, open steps, and anything there that says "not confirmed", "another phone" or "same person"
  create function pg_temp.rw_in(ln text, em text, net text, fn text default 'Rwtest') returns jsonb language sql as $f$
    select public.report_public_signup(jsonb_build_object('first_name', fn, 'last_name', ln, 'email', em, 'stamp', public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint)), net) $f$;
  -- "Use a different email": the same form, with the code this phone had
  create function pg_temp.rw_form2(old text, ln text, em text, net text, fn text default 'Rwtest') returns jsonb language sql as $f$
    select public.report_public_signup(jsonb_build_object('first_name', fn, 'last_name', ln, 'email', em, 'old', old, 'stamp', public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint)), net) $f$;
  -- does an answer show a made-up mobile (029 9999 dddd)? The last four digits anywhere but in the public sales rows, whose thousands of random ids hold
  -- any four digits by chance on live; and the whole number anywhere at all
  create function pg_temp.rw_shows(x jsonb, d text) returns int language sql as $f$
    select position(d in (x - 'rows')::text) + position('2999999' || right(d, 3) in regexp_replace(x::text, '[ -]', '', 'g')) $f$;
  create function pg_temp.rw_text(e text, net text) returns jsonb language plpgsql as $f$
  declare g public.text_log; k text := substr(md5(random()::text), 1, 12);   -- (the log never keeps the code itself, so the newest text gets one the check knows)
  begin
    select * into g from public.text_log where to_norm = e and ref_kind = 'report_texts' and code_hash is not null order by created_at desc, id limit 1;
    if g.status = 'queued' then perform public.text_log_result(g.id, 'rw-' || g.id, null); end if;
    update public.text_log set code_hash = encode(extensions.digest(k, 'sha256'), 'hex') where id = g.id;
    return public.report_public_text_open(k, net);
  end $f$;
  create function pg_temp.rw_tim(p_lead uuid) returns jsonb language plpgsql as $f$
  declare x jsonb;
  begin
    perform set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text, true);
    x := public.agent_report_signups(p_lead); perform set_config('request.jwt.claims', '', true); return x;
  end $f$;
  create function pg_temp.rw_page(p_contact uuid) returns jsonb language plpgsql as $f$
  declare x jsonb;
  begin
    perform set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text, true);
    x := public.agent_person_signups(p_contact); perform set_config('request.jwt.claims', '', true); return x;
  end $f$;
  create function pg_temp.rw_end(ln text) returns text language sql as $f$
    with p as (select * from public.crm_contacts where last_name = ln and archived_at is null), g as (select * from public.leads where contact_id in (select id from p)), t as (select * from public.crm_tasks where lead_id in (select id from g) and done_at is null)
    select (select count(*) from p) || ' person, ' || (select count(*) from g) || ' lead, ' || coalesce((select sum(jsonb_array_length(pg_temp.rw_tim(id))) from g), 0) || ' listed, ' || (select count(*) from t) || ' step, '
      || ((select count(*) from g where coalesce(notes, '') || said ~* 'not confirmed|(?<!confirmed since: )another phone gave|may be the email') + (select count(*) from t where title ~* 'not confirmed|another phone')
        + (select count(*) from public.person_links where contact_id in (select id from p) and doubt is not null) + (select count(*) from g, jsonb_array_elements(pg_temp.rw_tim(g.id)) e where e->>'email_typed' is not null or e->>'another' = 'true')) || ' marked' $f$;

  CHECK(pg_temp.rw_shows('{"rows": [["ab970812"]], "texts": {"mobile": "029 9999 9708"}}', '9708') > 0 and pg_temp.rw_shows('{"m": "ends 9708"}', '9708') > 0 and pg_temp.rw_shows('{"rows": [["+64 29 9999 9708"]]}', '9708') > 0
    and pg_temp.rw_shows('{"rows": [["ab970812"]], "texts": {"mobile": null}}', '9708') = 0, 'the check for a mobile showing: finds one, and is not fooled by a sale''s id');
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
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwfirst', 'email', 'RW-new@example.com', 'stamp', stamp, 'tag', 'print-letters', 'via', 'print'), 'rw-net-1');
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


  -- ══ THE ORDINARY JOURNEYS ══
  -- 1. sign up on a phone, open the link on it
  j := pg_temp.rw_in('Rwone', 'rw-one@example.com', 'rw-net-10'); tk := j->>'phone'; mt := j->>'token';
  perform public.report_public_more(tk, 'rw-net-10', '{"timing": "soon"}'); perform public.report_public_texts(tk, 'rw-net-10', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9701"}');
  j := public.report_public_report_kept(mt, 'rw-net-10', tk);
  CHECK(j->>'mine' = 'true' and j->'more'->>'email' = 'true' and j->'more'->>'timing' = 'soon' and j->'texts'->>'mobile' = '029 9999 9701' and not (j ? 'mail'), 'journey 1: the link opened on the phone: confirmed, with its answers and number');
  j := pg_temp.rw_text('+642999999701', 'rw-net-10'); j := public.report_public_more(tk, 'rw-net-10', '{"address": "1 Rwone Street, Rwvale", "own": "here", "away": "no", "call": true, "consent": true}');
  CHECK(j->'more'->>'consent' = 'true' and j->>'call_new' = 'true' and j->'person'->>'email' = 'rw-one@example.com' and j->'person'->>'phone' = 'false', 'journey 1: and may do everything from then on');
  CHECK(pg_temp.rw_end('Rwone') = '1 person, 1 lead, 1 listed, 1 step, 0 marked' and (select said not like '%(from the phone%' and kind = 'seller' from public.leads x where x.contact_id = (select contact_id from public.report_signups where email = 'rw-one@example.com')), 'journey 1: one person, one lead, nothing marked');

  -- 2. sign up on a phone, open the link on a laptop, then give everything on the phone, then look on the laptop
  j := pg_temp.rw_in('Rwtwo', 'rw-two@example.com', 'rw-net-11'); tk := j->>'phone'; mt := j->>'token'; j2 := public.report_public_report(tk, 'rw-net-11');
  j := public.report_public_report(mt, 'rw-net-12'); CHECK(j->>'ok' = 'true' and j->'more'->>'email' = 'true' and not (j ? 'mail'), 'journey 2: opened on the laptop');
  CHECK(public.report_public_report(tk, 'rw-net-11') = j2, 'journey 2: the phone''s report is the same, to the byte');
  j := public.report_public_more(tk, 'rw-net-11', '{"address": "2 Rwtwo Street, Rwvale", "timing": "year", "own": "here", "own_in": "Rwvale", "away": "yes"}'); j := public.report_public_texts(tk, 'rw-net-11', '{"suburbs": ["Rwvale", "Rwhill"], "mobile": "029 9999 9702"}');
  j := pg_temp.rw_text('+642999999702', 'rw-net-11'); CHECK(j->>'token' = tk and j->'texts'->>'state' = 'on', 'journey 2: its text''s link opens on the phone''s code');
  j := public.report_public_texts(tk, 'rw-net-11', '{"call": true}'); CHECK(j->>'mobile' = '029 9999 9702' and j->>'checked' = 'true', 'journey 2: a call uses the number it checked, not asked again');
  j := public.report_public_more(tk, 'rw-net-11', '{"call": true}'); CHECK(j->>'call_new' = 'true' and j->'person'->>'email' = 'rw-two@example.com' and j->'person'->>'phone' = 'true' and not (j->'person' ? 'repeat') and j->'person'->>'step' = 'true', 'journey 2: Tim''s email: theirs, asked on the phone that signed up');
  select * into s from public.report_signups where email = 'rw-two@example.com'; select * into l from public.leads where id = s.lead_id;
  CHECK(pg_temp.rw_end('Rwtwo') = '1 person, 1 lead, 1 listed, 1 step, 0 marked', 'journey 2: one person, one lead, nothing marked');
  CHECK(l.kind = 'seller' and l.said like '%(from the phone that signed up): Owns a home %Their address: 2 Rwtwo Street, Rwvale. Thinking of moving: in 6 to 12 months.%(from the phone that signed up): Asked Tim to call them.%' and exists (select 1 from public.crm_property_links where contact_id = s.contact_id and property_id = l.property_id and role = 'owner'), 'journey 2: every answer is on the lead, with where it came from');
  CHECK((select count(*) = 2 from public.crm_contact_methods where contact_id = s.contact_id and value_norm in ('rw-two@example.com', '02999999702')), 'journey 2: the email and the checked mobile are on their record');
  j := public.report_public_report(mt, 'rw-net-12');
  CHECK(j->'more' @> '{"address": true, "timing": "year", "call": true, "email": true}' and j->'texts'->>'state' = 'on' and j->'texts'->>'hidden' = 'true' and j->'texts'->'suburbs' = '["Rwvale", "Rwhill"]'::jsonb, 'journey 2: the laptop knows all of it is given');
  CHECK(pg_temp.rw_shows(j, '9702') = 0 and position('2 Rwtwo Street' in j::text) = 0, 'journey 2: and shows neither the mobile nor the address');
  j := public.report_public_report(tk, 'rw-net-11'); CHECK(j->'more' @> '{"address": true, "timing": "year", "call": true, "email": false}' and j->'texts'->>'mobile' = '029 9999 9702' and j->'mail'->>'to' = 'rw-two@example.com', 'journey 2: the phone has its own, and is not told the link was opened');

  -- 3. the same, but given on the laptop; then the link is opened on the phone
  j := pg_temp.rw_in('Rwthree', 'rw-three@example.com', 'rw-net-13'); tk := j->>'phone'; mt := j->>'token'; perform public.report_public_more(tk, 'rw-net-13', '{"timing": "soon"}'); j2 := public.report_public_report(tk, 'rw-net-13');
  perform public.report_public_report(mt, 'rw-net-14'); j := public.report_public_more(mt, 'rw-net-14', '{"address": "3 Rwthree Street, Rwvale", "timing": "watching", "own": "here", "away": "yes", "call": true, "consent": true}'); CHECK(j->>'call_new' = 'true' and j->'person'->>'phone' = 'false', 'journey 3: given on the laptop');
  j := public.report_public_texts(mt, 'rw-net-14', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9703"}'); CHECK(j->'texts'->>'mobile' = '029 9999 9703' and j->'send'->>'to' = '+642999999703', 'journey 3: with a mobile');
  j := pg_temp.rw_text('+642999999703', 'rw-net-14'); CHECK(j->>'token' = mt and j->'texts'->>'state' = 'on', 'journey 3: its text''s link opens on the laptop''s code');
  j := public.report_public_report(tk, 'rw-net-13'); CHECK(j = j2, 'journey 3: the phone''s report is the same, to the byte: its own earlier answer still, and nothing of the laptop''s');
  j := public.report_public_report_kept(mt, 'rw-net-13', tk);
  CHECK(j->>'mine' = 'true' and j->'more' @> '{"address": true, "timing": "watching", "call": true, "consent": true, "email": true}' and j->'texts'->>'mobile' = '029 9999 9703' and j->'texts'->>'state' = 'on' and not (j ? 'mail'), 'journey 3: the link opened on the phone: it sees it all');
  j := public.report_public_report(tk, 'rw-net-13'); CHECK(j->'more'->>'timing' = 'watching' and j->'texts'->>'mobile' = '029 9999 9703' and not (j ? 'mail'), 'journey 3: from then on, on its own code too');
  CHECK(pg_temp.rw_end('Rwthree') = '1 person, 1 lead, 1 listed, 1 step, 0 marked' and (select kind = 'seller' and said not like '%(from the phone%' from public.leads where id = (select lead_id from public.report_signups where email = 'rw-three@example.com')), 'journey 3: one person, one lead, nothing marked');

  -- 4. sign up on one phone, later on another with the same email; answers there, and the link opened there
  j := pg_temp.rw_in('Rwfour', 'rw-four@example.com', 'rw-net-15'); tk := j->>'phone'; mt := j->>'token'; perform public.report_public_more(tk, 'rw-net-15', '{"timing": "soon"}'); select * into s from public.report_signups where id = (j->>'id')::uuid;
  j := pg_temp.rw_in('Rwfour', 'rw-four@example.com', 'rw-net-16'); tk2 := j->>'phone'; CHECK(j->>'token' = mt and (select repeat_of = s.id from public.report_signups where id = (j->>'id')::uuid), 'journey 4: the second phone gets the same link by email');
  j2 := public.report_public_more(tk2, 'rw-net-16', '{"address": "4 Rwfour Street, Rwvale", "timing": "year", "own": "elsewhere", "away": "no", "call": true}'); CHECK(j2->>'call_new' = 'true' and j2->'person'->>'repeat' = 'step', 'journey 4: its call is emailed to Tim');
  perform public.report_public_mailed((j->>'id')::uuid, 'call', null);
  perform public.report_public_texts(tk2, 'rw-net-16', '{"suburbs": ["Rwhill"], "mobile": "029 9999 9704"}'); perform pg_temp.rw_text('+642999999704', 'rw-net-16');
  j2 := pg_temp.rw_tim(s.lead_id); CHECK(jsonb_array_length(j2) = 2 and j2->1->>'another' = 'true' and j2->1->>'same' = 'false' and j2->1->'texts'->>'mobile' = '029 9999 9704' and (select title like '%not confirmed%' from public.crm_tasks where lead_id = s.lead_id and done_at is null), 'journey 4: until then Tim sees another phone, not confirmed');
  j3 := public.report_public_report_kept(mt, 'rw-net-16', tk2);
  CHECK(j3->'more' @> '{"address": true, "timing": "soon", "call": true, "email": true}' and j3->'texts'->>'state' = 'on' and j3->'texts'->'suburbs' = '["Rwhill"]'::jsonb and not (j3 ? 'mail'), 'journey 4: the link opened there: everything is on their report, and what was answered first stands');
  CHECK(pg_temp.rw_end('Rwfour') = '1 person, 1 lead, 1 listed, 1 step, 0 marked', 'journey 4: one person, one lead, nothing marked');
  select * into s from public.report_signups where id = s.id; select * into l from public.leads where id = s.lead_id;
  CHECK(s.call_mailed_at is not null and l.kind = 'seller' and l.said like '%Their address: 4 Rwfour Street, Rwvale.%Asked Tim to call them.%' and s.own_home = 'elsewhere' and (select title in ('Call Rwtest', 'Call them: they asked from the sales report') and due_at <= now() from public.crm_tasks where lead_id = l.id and done_at is null) and exists (select 1 from public.crm_contact_methods where contact_id = s.contact_id and value_norm = '02999999704'), 'journey 4: the answers, the step, the number, and no second email about the call');
  j3 := public.report_public_more(tk2, 'rw-net-16', '{"call": true}'); CHECK(j3->>'ok' = 'true' and not (j3 ? 'call_new'), 'journey 4: the call is not asked for twice');
  j3 := public.report_public_report(tk2, 'rw-net-16'); j2 := public.report_public_report(mt, 'rw-net-16b'); CHECK(j3->'more' = j2->'more' and j3->'texts'->>'state' = 'on', 'journey 4: that phone and the link show the same from then on');
  CHECK(public.report_public_report(tk, 'rw-net-15')->'texts'->>'state' = 'none' and public.report_public_report(tk, 'rw-net-15')->'more'->>'address' = 'false' and public.report_public_report_kept(mt, 'rw-net-15', tk)->'more'->>'address' = 'true', 'journey 4: the first phone sees it once it opens the link too');

  -- 5. a call with a mobile nobody checked: 31 and 90 days later the number is still there for Tim
  delete from public.offer_hits where kind like 'report%'; j := pg_temp.rw_in('Rwfive', 'rw-five@example.com', 'rw-net-17'); tk := j->>'phone'; select * into s from public.report_signups where id = (j->>'id')::uuid;
  j := pg_temp.rw_in('Rwfive', 'rw-five@example.com', 'rw-net-18'); tk2 := j->>'phone';
  perform public.report_public_texts(tk, 'rw-net-17', '{"call": true, "mobile": "029 9999 9705"}'); perform public.report_public_more(tk, 'rw-net-17', '{"call": true}'); perform public.report_public_texts(tk2, 'rw-net-18', '{"call": true, "mobile": "029 9999 9706"}'); perform public.report_public_more(tk2, 'rw-net-18', '{"call": true}');
  for n in 1 .. 2 loop
    update public.report_signups set created_at = created_at - interval '45 days', opened_at = opened_at - interval '45 days', last_opened_at = last_opened_at - interval '45 days', instant_at = instant_at - interval '45 days', email_asked_at = email_asked_at - interval '45 days', last_sent_at = last_sent_at - interval '45 days', more_at = more_at - interval '45 days' where last_name = 'Rwfive';
    perform public.report_signup_guard(public.offer_net('rw-net-x'), null, stamp, false); perform public.report_texts_run();
    j := pg_temp.rw_tim(s.lead_id); CHECK(j->0->'texts'->'call'->>'mobile' = '029 9999 9705' and j->1->'texts'->'call'->>'mobile' = '029 9999 9706' and j->1->>'another' = 'true', 'journey 5: weeks later, both numbers are still there for Tim');
    CHECK(public.report_public_report(tk, 'rw-net-17')->>'ok' = 'true' and public.report_public_report(tk2, 'rw-net-18')->>'ok' = 'true', 'journey 5: and both phones'' codes still open the report');
  end loop;
  update public.report_signups set created_at = created_at - interval '40 days' where last_name = 'Rwfive';

  -- 6. a typing slip: the form again with the right email, then confirmed
  delete from public.offer_hits where kind like 'report%'; j := pg_temp.rw_in('Rwsix', 'rw-sixx@example.com', 'rw-net-19'); tk := j->>'phone'; mt := j->>'token'; perform public.report_public_more(tk, 'rw-net-19', '{"timing": "soon", "call": true}'); select * into s from public.report_signups where id = (j->>'id')::uuid;
  j2 := pg_temp.rw_form2(tk, 'Rwsix', 'RW-six@example.com', 'rw-net-19'); select * into s2 from public.report_signups where id = (j2->>'id')::uuid; j3 := public.report_public_report(j2->>'phone', 'rw-net-19');
  CHECK(j2->>'phone' <> tk and j2->>'send' = 'true' and s2.id <> s.id and s2.lead_id <> s.lead_id and s2.email_ask = 'rw-six@example.com' and j3->'more' @> '{"timing": null, "call": false, "address": false}' and j3->'mail'->>'to' = 'rw-six@example.com', 'journey 6: a sign-up and code of its own, and a fresh report');
  j3 := public.report_public_report_kept(j2->>'token', 'rw-net-19', j2->>'phone');
  CHECK(j3->'more'->>'email' = 'true' and (select email = 'rw-six@example.com' from public.report_signups where id = s2.id) and (select email is null and email_ask = 'rw-sixx@example.com' and timing = 'soon' and call_asked_at is not null and lead_id = s.lead_id from public.report_signups where id = s.id), 'journey 6: the new link confirms the new one; the old one is as it was, its call still waiting');
  CHECK((select notes like '%: the phone that gave the email rw-sixx@example.com as Rwtest Rwsix has since given another email, rw-six@example.com.' from public.leads where id = s.lead_id) and (select doubt is not null and doubt_contact_id = s.contact_id from public.person_links where source = 'lead' and source_id = s2.lead_id), 'journey 6: Tim is told on the old lead, and asked: Same person?');

  -- 7. the form sent twice, because the first answer was lost: the page only has the second code
  j2 := pg_temp.rw_in('Rwseven', 'rw-seven@example.com', 'rw-net-21'); j := pg_temp.rw_in('Rwseven', 'rw-seven@example.com', 'rw-net-21'); tk := j->>'phone'; CHECK(j->>'ok' = 'true' and j->>'token' = j2->>'token', 'journey 7: one link, sent twice');
  perform public.report_public_more(tk, 'rw-net-21', '{"address": "7 Rwseven Street, Rwvale", "timing": "year", "own": "here", "away": "no", "call": true}'); perform public.report_public_texts(tk, 'rw-net-21', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9707"}'); perform pg_temp.rw_text('+642999999707', 'rw-net-21');
  j := public.report_public_report_kept(j->>'token', 'rw-net-21', tk); CHECK(j->'more' @> '{"address": true, "timing": "year", "call": true, "email": true}' and j->'texts'->>'state' = 'on', 'journey 7: the link opened: everything is there');
  CHECK(pg_temp.rw_end('Rwseven') = '1 person, 1 lead, 1 listed, 1 step, 0 marked' and (select title = 'Call them: they asked from the sales report' or title = 'Call Rwtest' from public.crm_tasks where lead_id = (select lead_id from public.report_signups where email = 'rw-seven@example.com') and done_at is null) and exists (select 1 from public.crm_contact_methods where value_norm = '02999999707'), 'journey 7: one person, one lead, nothing marked');

  -- 8. a reader from before (068, one code only) types their email on a new phone and opens the link there
  insert into public.report_signups (id, token_hash, first_name, last_name, email, mobile, mobile_norm, via, net_hash) select x, public.report_token_hash(public.report_token(x)), 'Rwtest', 'Rweight', 'rw-eight@example.com', '029 9999 9708', '02999999708', 'online', repeat('b', 64) from (select gen_random_uuid() x) y returning * into s;
  mt := public.report_token(s.id); j := public.report_public_report(mt, 'rw-net-22'); select * into s from public.report_signups where id = s.id; CHECK(jsonb_array_length(j->'rows') > 0 and not (j ? 'mail') and j->'more'->>'email' = 'true' and j->'texts'->>'mobile' = '029 9999 9708' and s.lead_id is not null and s.instant_at is null, 'journey 8: their old link opens as it did');
  j := pg_temp.rw_in('Rweight', 'rw-eight@example.com', 'rw-net-23'); tk := j->>'phone'; CHECK(j->>'token' = mt and tk <> mt and pg_temp.rw_shows(public.report_public_report(tk, 'rw-net-23'), '9708') = 0, 'journey 8: their own link by email, and nothing of theirs on the new phone');
  perform public.report_public_more(tk, 'rw-net-23', '{"timing": "soon", "address": "8 Rweight Street, Rwvale"}'); j := public.report_public_report_kept(mt, 'rw-net-23', tk);
  CHECK(j->'more' @> '{"address": true, "timing": "soon", "email": true}' and j->'texts'->>'mobile' = '029 9999 9708' and public.report_public_report(tk, 'rw-net-23')->'more'->>'timing' = 'soon', 'journey 8: opened there: the old report, with the new answers');
  perform public.report_public_more(mt, 'rw-net-23', '{"consent": true}'); CHECK(pg_temp.rw_end('Rweight') = '1 person, 1 lead, 1 listed, 1 step, 0 marked' and (select consent and phone_says is null from public.report_signups where id = s.id), 'journey 8: one person, one lead, nothing marked, and a yes counts');

  -- 9. a sale text reader gives their email
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwnine', 'mobile', '029 9999 9709', 'suburbs', jsonb_build_array('Rwvale'), 'stamp', stamp), 'rw-net-24');
  j := pg_temp.rw_text('+642999999709', 'rw-net-24'); tk := j->>'token'; CHECK(j->>'open' = 'false' and public.report_public_report(tk, 'rw-net-24')->>'limited' = 'true', 'journey 9: behind the wall until an email is given');
  j := public.report_public_text_email(tk, 'rw-net-24', 'rw-nine@example.com'); mt := j->>'token'; j2 := public.report_public_report(tk, 'rw-net-24');
  CHECK(j->>'phone' = tk and j->>'now' = 'true' and jsonb_array_length(j2->'rows') > 0 and j2->'mail'->>'to' = 'rw-nine@example.com' and j2->'texts'->>'state' = 'on', 'journey 9: given: the whole report, at once');
  perform public.report_public_more(tk, 'rw-net-24', '{"timing": "year"}'); update public.report_signups set email_asked_at = now() - interval '40 days' where last_name = 'Rwnine'; perform public.report_signup_guard(public.offer_net('rw-net-x'), null, stamp, false);
  j := public.report_public_report_kept(mt, 'rw-net-24', tk); CHECK(j->>'mine' = 'true' and j->'more' @> '{"timing": "year", "email": true}' and j->'texts'->>'mobile' = '029 9999 9709', 'journey 9: its link does not stop after 30 days, and confirms the email');
  CHECK(pg_temp.rw_end('Rwnine') = '1 person, 1 lead, 1 listed, 1 step, 0 marked' and (select count(*) = 2 from public.crm_contact_methods where value_norm in ('rw-nine@example.com', '02999999709')), 'journey 9: one person, one lead, nothing marked');

  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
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


  -- ══ THE UNFRIENDLY ONES ══
  -- A. someone types another person's email. The same steps on three phones: an email nobody has opened, one its owner has opened (and given things
  -- through), and one a stranger already had. Every answer must be the same, today and 31 days on
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  create function pg_temp.rw_steps(em text, tk text, mob text, late boolean) returns text language plpgsql as $f$
  declare a jsonb := '[]'; x jsonb; net text := 'rw-steps-' || em || late;
  begin
    x := public.report_public_report(tk, net); a := a || jsonb_build_array(x - 'rows' - 'look');
    if late then x := public.report_public_text_email(tk, net, em); return replace(replace(replace((a || jsonb_build_array(x - 'id' - 'token' - 'first_name'))::text, em, 'EMAIL'), tk, 'CODE'), mob, 'MOBILE'); end if;
    foreach x in array array['{"timing": "soon"}', '{"address": "9 Rwtyped Road, Rwvale", "own": "no", "away": "no"}', '{"call": true}', '{"call": true}', '{"consent": true}']::jsonb[] loop
      x := public.report_public_more(tk, net, x); a := a || jsonb_build_array(x - 'id' - 'lead_id' - 'person'); end loop;   -- (the door keeps these to itself)
    foreach x in array array[jsonb_build_object('call', true), jsonb_build_object('call', true, 'mobile', mob), jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', mob), '{"stop": true}', jsonb_build_object('suburbs', jsonb_build_array('Rwhill'), 'mobile', mob)] loop
      update public.text_log set created_at = created_at - interval '2 days' where to_norm = public.report_text_e164(mob);   -- (one first text a number a day)
      x := public.report_public_texts(tk, net, x); a := a || jsonb_build_array(x - 'send' || jsonb_build_object('sent', x->'send' <> 'null'::jsonb)); end loop;
    x := public.report_public_text_email(tk, net, em); a := a || jsonb_build_array(x - 'id' - 'token' - 'first_name'); x := public.report_public_report(tk, net); a := a || jsonb_build_array(x - 'rows' - 'look');
    return replace(replace(replace(a::text, em, 'EMAIL'), tk, 'CODE'), mob, 'MOBILE');
  end $f$;
  j := pg_temp.rw_in('Rwtypa', 'rw-qa@example.com', 'rw-net-30'); j2 := pg_temp.rw_in('Rwtypb', 'rw-qb@example.com', 'rw-net-31'); perform pg_temp.rw_in('Rwowner', 'rw-qc@example.com', 'rw-net-32', 'Rwqueen'); j3 := pg_temp.rw_in('Rwtypc', 'rw-qc@example.com', 'rw-net-33');
  ph := array[j->>'phone', j2->>'phone', j3->>'phone']; mt := j2->>'token'; select * into s from public.report_signups where last_name = 'Rwtypb'; select * into s2 from public.report_signups where last_name = 'Rwowner';
  CHECK((select string_agg(k, ',' order by k) from jsonb_object_keys(j) k) = (select string_agg(k, ',' order by k) from jsonb_object_keys(j3) k) and j - array['id', 'phone', 'token', 'email', 'first_name'] = j3 - array['id', 'phone', 'token', 'email', 'first_name'], 'a new email and a known one: the form''s answer is the same');
  perform public.report_public_report(mt, 'rw-net-34'); perform public.report_public_report(j3->>'token', 'rw-net-35');   -- both owners open their links, and give things
  perform public.report_public_more(mt, 'rw-net-34', '{"timing": "watching", "address": "5 Rwhome Street, Rwvale", "own": "here", "away": "yes", "call": true, "consent": true}'); perform public.report_public_texts(mt, 'rw-net-34', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9730"}'); perform pg_temp.rw_text('+642999999730', 'rw-net-34'); perform public.report_public_report(j3->>'token', 'rw-net-35');
  tr := array[pg_temp.rw_steps('rw-qa@example.com', ph[1], '029 9999 9731', false), pg_temp.rw_steps('rw-qb@example.com', ph[2], '029 9999 9732', false), pg_temp.rw_steps('rw-qc@example.com', ph[3], '029 9999 9733', false)];
  CHECK(length(tr[1]) > 3000 and tr[1] = tr[2], 'never opened, and opened by its owner: every answer to the typist is the same, to the byte');
  CHECK(tr[1] = tr[3], 'a sign-up of its own, and another phone of a known one: the same too');
  if tr[1] <> tr[2] or tr[1] <> tr[3] then out := out || E'\n[A] ' || tr[1] || E'\n[B] ' || tr[2] || E'\n[C] ' || tr[3] || E'\n'; end if;
  j := public.report_public_report(mt, 'rw-net-34'); CHECK(pg_temp.rw_shows(j, '9732') = 0 and position('Rwtyped' in j::text) = 0 and position('9730' in tr[2]) = 0 and position('Rwhome' in tr[2]) = 0, 'neither sees the other''s mobile or address');
  CHECK((select status = 'checked' and by_mail from public.report_texts where signup_id = s.id and mobile_e164 = '+642999999730') and exists (select 1 from public.report_signups x join public.report_texts y on y.signup_id = x.id where x.repeat_of = s.id and y.mobile_e164 = '+642999999732') and j->'texts'->>'state' = 'on' and j->'texts'->>'mobile' = '029 9999 9730', 'the phone''s number is kept beside the owner''s, whose texts go on');
  CHECK((select e->>'another' = 'true' and e->'texts'->>'mobile' = '029 9999 9732' from jsonb_array_elements(pg_temp.rw_tim(s.lead_id)) with ordinality x(e, o) where o = 2) and jsonb_array_length(pg_temp.rw_tim(s.lead_id)) = 2, 'and Tim sees both');
  select * into l from public.leads where id = s2.lead_id; j := pg_temp.rw_tim(s2.lead_id);
  CHECK(l.said !~ 'Rwtyped|973' and l.kind = 'buyer' and (select address = '' and timing is null and call_asked_at is null from public.report_signups where id = s2.id) and not exists (select 1 from public.crm_contact_methods where contact_id = s2.contact_id and value_norm like '%973%'), 'another phone''s answers change nothing of the confirmed person''s');
  CHECK(l.notes like 'Sales report, % not confirmed: another phone gave the email rw-qc@example.com as Rwtest Rwtypc.%It is thinking of moving in the next 6 months.%It gave the address 9 Rwtyped Road, Rwvale, doesn''t own a home in Dunedin%asked Tim to call them.%' and j->1->>'another' = 'true' and j->1->>'address' = '9 Rwtyped Road, Rwvale' and j->1->'texts'->>'mobile' = '029 9999 9733', 'Tim sees them, dated and not confirmed');
  CHECK((select title like '%, not confirmed: Rwtest Rwtypc' and due_at <= now() from public.crm_tasks where lead_id = s2.lead_id and done_at is null), 'and a step due for the call');
  update public.report_signups set created_at = created_at - interval '31 days', instant_at = instant_at - interval '31 days', opened_at = opened_at - interval '31 days', last_opened_at = last_opened_at - interval '31 days', email_asked_at = email_asked_at - interval '31 days', email_proven_at = email_proven_at - interval '31 days', last_sent_at = last_sent_at - interval '31 days' where last_name in ('Rwtypa', 'Rwtypb', 'Rwtypc', 'Rwowner');
  delete from public.offer_hits where kind like 'report%'; perform public.report_signup_guard(public.offer_net('rw-net-x'), null, stamp, false);
  tr := array[pg_temp.rw_steps('rw-qa@example.com', ph[1], '029 9999 9731', true), pg_temp.rw_steps('rw-qb@example.com', ph[2], '029 9999 9732', true), pg_temp.rw_steps('rw-qc@example.com', ph[3], '029 9999 9733', true)];
  CHECK(tr[1] like '%"ok": true%' and tr[1] = tr[2] and tr[1] = tr[3], '31 days on: all three still open, and answer the same');
  for n in 1 .. 3 loop j := public.report_public_text_email(ph[1], 'rw-net-36', 'rw-qa@example.com'); j2 := public.report_public_text_email(ph[2], 'rw-net-37', 'rw-qb@example.com'); end loop; CHECK(j->>'reason' = 'too_many_emails' and j = j2, 'three emails a day from one phone, whoever has opened them');
  j := public.report_public_more(ph[2], 'rw-net-37', '{"consent": true}'); CHECK(j->'more'->>'consent' = 'false', 'the typist can''t say yes to the market update for them');
  j := public.report_public_report_kept(ph[2], 'rw-net-37', ph[2]); CHECK(not (j ? 'mine') and (select phone_says is not null from public.report_signups where id = s.id), 'its own code alone proves nothing');
  -- the owner's stop does not reach the typist's page, and the typist can't stop a number given through the link
  j := pg_temp.rw_in('Rwstop', 'rw-stop@example.com', 'rw-net-38'); tk := j->>'phone'; mt := j->>'token'; perform public.report_public_report(mt, 'rw-net-39'); perform public.report_public_texts(mt, 'rw-net-39', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9734"}');
  j2 := public.report_public_texts(tk, 'rw-net-38', '{"stop": true}'); j3 := public.report_public_texts(tk, 'rw-net-38', '{"call": true}');
  CHECK(j2->'texts'->>'state' = 'none' and j3->'mobile' = 'null'::jsonb and pg_temp.rw_shows(j2 - 'id', '9734') = 0 and pg_temp.rw_shows(j3 - 'id', '9734') = 0 and (select status = 'waiting' and by_mail from public.report_texts where mobile_e164 = '+642999999734'), 'the phone can neither stop nor learn a number given through the link');

  delete from public.offer_hits where kind like 'report%';
  -- B. a lead Tim has closed: whoever gives the email next is new. First, one never confirmed
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwshut', 'email', 'rw-shut@example.com', 'stamp', stamp), 'rw-net-40'); select * into s from public.report_signups where id = (j->>'id')::uuid;
  j3 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwafter', 'email', 'rw-shut@example.com', 'stamp', stamp), 'rw-net-41');
  perform set_config('request.jwt.claims', agent, true); perform public.agent_lead_close(s.lead_id, 'not_selling', ''); perform set_config('request.jwt.claims', '', true);
  CHECK((select status = 'closed' from public.leads where id = s.lead_id) and (public.report_signup_known('rw-shut@example.com')).id is null, 'closed by Tim: its email is not a known one');
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwowner', 'email', 'rw-shut@example.com', 'stamp', stamp), 'rw-net-42'); select * into s2 from public.report_signups where id = (j2->>'id')::uuid; select * into l2 from public.leads where id = s2.lead_id;
  CHECK(s2.repeat_of is null and s2.contact_id is not null and s2.contact_id <> s.contact_id and l2.status = 'open' and l2.id <> s.lead_id and j2->>'token' <> j->>'token', 'so the owner is new: a sign-up, person, lead and link of their own');
  CHECK((public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwthird', 'email', 'rw-shut@example.com', 'stamp', stamp), 'rw-net-43')->>'token') = j2->>'token', 'and theirs is the one known from then on');
  j3 := public.report_public_more(j3->>'phone', 'rw-net-41', '{"timing": "soon", "call": true}');
  CHECK(j3->>'ok' = 'true' and j3->>'call_new' = 'true' and j3->'person'->>'repeat' = 'closed' and j3->'person'->>'step' = 'false' and j3->>'lead_id' = s.lead_id::text and (select repeat_of = s.id and timing = 'soon' and call_asked_at is not null from public.report_signups where last_name = 'Rwafter') and (select notes like '%as Rwtest Rwafter. It is thinking of moving in the next 6 months, asked Tim to call them.%' and status = 'closed' from public.leads where id = s.lead_id) and coalesce((select notes from public.leads where id = l2.id), '') not like '%Rwafter%', 'another phone of the closed one: its answers stay on its row, and its call still emails Tim, who is told the lead is closed');
  perform public.report_public_report(j2->>'token', 'rw-net-44'); select * into s2 from public.report_signups where id = s2.id; CHECK(s2.email = 'rw-shut@example.com' and s2.email_proven_at is not null and not s2.tell_tim, 'they confirm it on their own lead');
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

  -- C. "Use a different email" is the form again, whatever is so of the email it leaves: never opened, opened by its owner, or another phone's
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  create function pg_temp.rw_leave(k text, prep text) returns text language plpgsql as $f$   -- signs up, prepares the old email as asked, leaves it: what the page is told, and the report it then has
  declare a jsonb; c jsonb; w jsonb; em text := 'rw-lv' || k || '@example.com'; net text := 'rw-lv-' || k; nw text := 'rw-lvn' || k || '@example.com';
  begin
    if prep = 'repeat' then perform pg_temp.rw_in('Rwlvfirst' || k, em, net || 'a', 'Rwfirst'); end if;
    a := pg_temp.rw_in('Rwleaver', em, net, 'Rwlv' || k);
    if prep = 'repeated' then perform pg_temp.rw_in('Rwlvnext' || k, em, net || 'b', 'Rwnext'); end if;
    if prep = 'opened' then perform public.report_public_report(a->>'token', net || 'c'); perform public.report_public_more(a->>'token', net || 'c', '{"timing": "watching"}'); end if;
    if prep = 'closed' then update public.leads set status = 'closed', closed_at = now(), closed_reason = 'other' where id = (select lead_id from public.report_signups where id = (a->>'id')::uuid); end if;
    perform public.report_public_more(a->>'phone', net, '{"timing": "soon", "address": "5 Rwleaver Street, Rwvale", "call": true}');
    w := public.report_public_text_email(a->>'phone', net, nw);
    c := pg_temp.rw_form2(a->>'phone', 'Rwleaver', nw, net, 'Rwlv' || k);
    return replace(replace(replace(jsonb_build_array(w, c - 'id' - 'phone' - 'token', c->>'phone' <> a->>'phone', c->>'token' <> a->>'token', public.report_public_report(c->>'phone', net) - 'rows' - 'look', public.report_public_report(a->>'phone', net) - 'rows' - 'look')::text, nw, 'NEW'), em, 'OLD'), 'Rwlv' || k, 'NAME');
  end $f$;
  tr := array[pg_temp.rw_leave('a', ''), pg_temp.rw_leave('b', 'opened'), pg_temp.rw_leave('c', 'repeated'), pg_temp.rw_leave('d', 'repeat'), pg_temp.rw_leave('e', 'closed')];
  CHECK(tr[1] like '[{"ok": false, "reason": "other_email"}, {"ok": true,%' and tr[1] = tr[2] and tr[1] = tr[3] and tr[1] = tr[4] and tr[1] = tr[5], 'leaving an email never opened, opened, given on another phone, someone else''s, or of a closed lead: the same answers and the same fresh screen, to the byte');
  if tr[1] <> tr[2] or tr[1] <> tr[3] or tr[1] <> tr[4] or tr[1] <> tr[5] then out := out || E'\n[A] ' || tr[1] || E'\n[B] ' || tr[2] || E'\n[C] ' || tr[3] || E'\n[D] ' || tr[4] || E'\n[E] ' || tr[5] || E'\n'; end if;
  select * into s from public.report_signups where email_ask = 'rw-lvb@example.com'; select * into s2 from public.report_signups where email_ask = 'rw-lvnb@example.com';
  CHECK(s.email = 'rw-lvb@example.com' and s.timing = 'soon' and s2.timing is null and s2.address = '' and s2.call_asked_at is null and s2.mobile is null and s2.lead_id <> s.lead_id, 'nothing is carried over, and nothing of the owner''s has moved');
  CHECK((select notes like '%: the phone that gave the email rw-lvd@example.com as Rwlvd Rwleaver has since given another email, rw-lvnd@example.com.%' from public.leads where id = (select kn.lead_id from public.report_signups rp join public.report_signups kn on kn.id = rp.repeat_of where rp.email_ask = 'rw-lvd@example.com')) and (select doubt is null from public.person_links where source = 'lead' and source_id = (select lead_id from public.report_signups where email_ask = 'rw-lvnd@example.com')), 'someone else''s email, left: the line, and nobody is asked if they are that person');
  -- the question: against the old person when nothing else is asked yet, and never over one that is
  j := pg_temp.rw_in('Rwann', 'rw-ann1@example.com', 'rw-net-50', 'Rwann'); select * into s from public.report_signups where id = (j->>'id')::uuid; j2 := pg_temp.rw_form2(j->>'phone', 'Rwannie', 'rw-ann2@example.com', 'rw-net-50', 'Rwanne'); select * into pl from public.person_links where source = 'lead' and source_id = (select lead_id from public.report_signups where id = (j2->>'id')::uuid);
  CHECK(pl.doubt = 'Same phone as Rwann Rwann, who first gave another email. Check whether they are the same person.' and pl.doubt_contact_id = s.contact_id, 'another name on the new form: Same person?, against the old one');
  j3 := pg_temp.rw_form2(j2->>'phone', 'Rwclient', 'rw-ann3@example.com', 'rw-net-50'); select * into pl from public.person_links where source = 'lead' and source_id = (select lead_id from public.report_signups where id = (j3->>'id')::uuid); CHECK(pl.doubt like 'Same name as %', 'a question about someone else is not written over');
  -- an old code that is not a phone's own, or no code: nothing is written, and the answer is the same
  select md5(string_agg(id || coalesce(notes, '') || said, '|' order by id)) into snap from public.leads; n := (select count(*) from public.leads);
  foreach mt in array array['nonsense', repeat('A', 43), (j->>'token'), ''] loop j3 := pg_temp.rw_form2(mt, 'Rwcode', 'rw-code' || n || '@example.com', 'rw-net-51' || n); n := n + 1; CHECK((select string_agg(k, ',' order by k) from jsonb_object_keys(j3) k) = (select string_agg(k, ',' order by k) from jsonb_object_keys(j) k), 'an old code that proves nothing changes no answer'); end loop;
  CHECK(snap = (select md5(string_agg(id || coalesce(notes, '') || said, '|' order by id)) from public.leads where contact_id is null or contact_id not in (select id from public.crm_contacts where last_name = 'Rwcode')), 'and writes nothing on any lead');   -- (live has leads with no person yet)
  select * into s from public.report_signups where email_ask = 'rw-ann1@example.com'; for n in 1 .. 14 loop perform pg_temp.rw_form2(j->>'phone', 'Rwmany' || chr(96 + n), 'rw-many' || n || '@example.com', 'rw-net-52' || n); end loop;
  CHECK((select (length(notes) - length(replace(notes, 'has since given another email', ''))) / length('has since given another email') = 10 from public.leads where id = s.lead_id), 'one line a sign-up, and ten a day at most');
  -- a sale text reader: the first email in place, with its 3 a day; after that the form
  delete from public.offer_hits where kind like 'report%';
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwtexter', 'mobile', '029 9999 9740', 'suburbs', jsonb_build_array('Rwvale'), 'stamp', stamp), 'rw-net-55'); tk := pg_temp.rw_text('+642999999740', 'rw-net-55')->>'token'; select * into s from public.report_signups where last_name = 'Rwtexter';
  j := public.report_public_text_email(tk, 'rw-net-55', 'rw-texterr@example.com'); CHECK(j->>'now' = 'true' and j->>'phone' = tk and (select id = s.id and lead_id = s.lead_id and instant_at is not null from public.report_signups where email_ask = 'rw-texterr@example.com'), 'a sale text reader gives an email: the same sign-up, person and lead');
  CHECK(public.report_public_text_email(tk, 'rw-net-55', 'rw-texter@example.com') = '{"ok": false, "reason": "other_email"}'::jsonb and (select email_ask = 'rw-texterr@example.com' from public.report_signups where id = s.id), 'another email after that is the form''s');
  for n in 1 .. 3 loop j2 := public.report_public_text_email(tk, 'rw-net-55' || n, 'rw-texterr@example.com'); end loop; CHECK(j2->>'reason' = 'too_many_emails' and (select count(*) = 3 from public.offer_hits where kind = 'report_send' and net = 'sig:' || s.id), 'three emails a day, the first included');
  perform public.report_public_more(tk, 'rw-net-55', '{"call": true}'); j3 := pg_temp.rw_form2(tk, 'Rwtexter', 'rw-texter@example.com', 'rw-net-55'); select * into s2 from public.report_signups where id = (j3->>'id')::uuid;
  CHECK(s2.id <> s.id and s2.way_in = 'report' and s2.mobile is null and s2.call_asked_at is null and (select signup_id = s.id and status = 'checked' from public.report_texts where mobile_e164 = '+642999999740') and (select call_asked_at is not null from public.report_signups where id = s.id) and exists (select 1 from public.crm_contact_methods where contact_id = s.contact_id and value_norm = '02999999740') and not exists (select 1 from public.crm_contact_methods where contact_id = s2.contact_id and value_norm = '02999999740'), 'their number, texts and call stay with the first');
  REFUSED(perform public.report_public_text_email(j3->>'phone', 'rw-net-57', 'not an email'), 'Please check your email address', 'an email that is not one');
  CHECK((select count(email_token_hash) = count(distinct email_token_hash) and count(token_hash) = count(distinct token_hash) from public.report_signups), 'no two rows share a code');
  j := pg_temp.rw_in('Rwjunk', 'rw-junk@example.com', 'rw-net-59'); update public.report_signups set lead_id = null where id = (j->>'id')::uuid; j2 := pg_temp.rw_in('Rwreal', 'rw-junk@example.com', 'rw-net-59b'); CHECK((select repeat_of is null and lead_id is not null from public.report_signups where id = (j2->>'id')::uuid), 'an email whose lead Tim deleted makes a new lead');

  -- D. a stop goes to every request for a number that was checked
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  create function pg_temp.rw_pair(ln text, mob text, e text) returns jsonb language plpgsql as $f$   -- one number on a sign-up and on a repeat of another email's
  declare a jsonb := pg_temp.rw_in(ln, 'rw-' || lower(ln) || '@example.com', 'rw-net-' || ln); b jsonb;
  begin
    perform pg_temp.rw_in(ln || 'x', 'rw-' || lower(ln) || 'x@example.com', 'rw-net-' || ln || 'x'); b := pg_temp.rw_in(ln || 'y', 'rw-' || lower(ln) || 'x@example.com', 'rw-net-' || ln || 'y');
    perform public.report_public_texts(a->>'phone', 'rw-net-' || ln, jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', mob)); perform pg_temp.rw_text(e, 'rw-net-' || ln); update public.text_log set created_at = created_at - interval '2 days' where to_norm = e;
    perform public.report_public_texts(b->>'phone', 'rw-net-' || ln || 'y', jsonb_build_object('suburbs', jsonb_build_array('Rwhill'), 'mobile', mob)); update public.report_texts set status = 'checked', checked_at = now() where mobile_e164 = e;
    return jsonb_build_object('a', a->>'phone', 'b', b->>'phone', 'a_id', a->>'id', 'b_id', b->>'id');
  end $f$;
  j := pg_temp.rw_pair('Rwpage', '029 9999 9750', '+642999999750'); perform public.report_public_texts(j->>'b', 'rw-net-60', '{"stop": true}'); CHECK((select count(*) = 2 and bool_and(status = 'stopped' and stop_how = 'page') from public.report_texts where mobile_e164 = '+642999999750'), 'stopped on one page: stopped on both rows');
  j := pg_temp.rw_pair('Rwtap', '029 9999 9751', '+642999999751'); perform set_config('request.jwt.claims', agent, true); perform public.agent_report_text_stop((j->>'b_id')::uuid); perform set_config('request.jwt.claims', '', true); CHECK((select count(*) = 2 and bool_and(status = 'stopped' and stop_how = 'tim') from public.report_texts where mobile_e164 = '+642999999751'), 'stopped by Tim on one lead: both');
  j := pg_temp.rw_pair('Rwreply', '029 9999 9752', '+642999999752'); perform public.text_stop_number('+642999999752', 'reply', 'STOP'); CHECK((select count(*) = 2 and bool_and(status = 'stopped' and stop_how = 'reply') from public.report_texts where mobile_e164 = '+642999999752'), 'stopped by a STOP reply: both');
  j := pg_temp.rw_in('Rwnew', 'rw-unch@example.com', 'rw-net-61'); perform public.report_public_texts(j->>'phone', 'rw-net-61', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9753"}'); update public.report_texts set status = 'checked', checked_at = now() where mobile_e164 = '+642999999753';
  j2 := pg_temp.rw_in('Rwrude', 'rw-rude@example.com', 'rw-net-62'); update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999753'; perform public.report_public_texts(j2->>'phone', 'rw-net-62', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9753"}'); perform public.report_public_texts(j2->>'phone', 'rw-net-62', '{"stop": true}');
  CHECK((select status = 'checked' from public.report_texts where signup_id = (j->>'id')::uuid), 'a number only typed, never checked, stops nobody else''s');

  -- E. another phone's texts meet the sign-up's when it opens the link: one number becomes one request; two numbers stay two
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  j := pg_temp.rw_in('Rwboth', 'rw-both@example.com', 'rw-net-64'); mt := j->>'token'; tk := j->>'phone'; j2 := pg_temp.rw_in('Rwboth', 'rw-both@example.com', 'rw-net-65'); tk2 := j2->>'phone';
  perform public.report_public_texts(tk, 'rw-net-64', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9760"}'); update public.text_log set status = 'sent', sent_at = now(), created_at = created_at - interval '3 days' where to_norm = '+642999999760';
  perform public.report_public_texts(tk2, 'rw-net-65', '{"suburbs": ["Rwhill"], "mobile": "029 9999 9760"}'); perform pg_temp.rw_text('+642999999760', 'rw-net-65');
  j3 := public.report_public_report_kept(mt, 'rw-net-65', tk2);
  CHECK(j3->>'mine' = 'true' and j3->'texts'->>'state' = 'on' and j3->'texts'->'suburbs' = '["Rwhill"]'::jsonb and (select count(*) = 2 and count(consent_words) = 2 from public.report_texts where mobile_e164 = '+642999999760') and (select count(*) = 2 from public.text_log x join public.report_texts y on y.id = x.ref_id where x.to_norm = '+642999999760'), 'one number on both: each keeps its request, with its own yes, and every text sent is still listed');
  update public.text_log set created_at = created_at - interval '3 days' where to_norm = '+642999999760'; perform public.report_public_texts(tk2, 'rw-net-65', '{"stop": true}'); CHECK((select count(*) = 1 from public.report_texts where mobile_e164 = '+642999999760' and status = 'stopped' and checked_at is not null) and public.report_text_page_stopped('+642999999760'), 'and a stop on it holds'); perform public.report_public_texts(tk2, 'rw-net-65', '{"suburbs": ["Rwhill"]}');
  j2 := pg_temp.rw_in('Rwboth', 'rw-both@example.com', 'rw-net-66'); tk2 := j2->>'phone'; perform public.report_public_texts(tk2, 'rw-net-66', '{"suburbs": ["Rwhill"], "mobile": "029 9999 9761"}'); perform public.report_public_more(tk2, 'rw-net-66', '{"timing": "soon"}');
  j3 := public.report_public_report_kept(mt, 'rw-net-66', tk2); j := pg_temp.rw_tim((select lead_id from public.report_signups where email = 'rw-both@example.com'));
  CHECK(j3->>'mine' = 'true' and j3->'more'->>'timing' = 'soon' and j3->'texts'->>'mobile' = '029 9999 9761' and public.report_public_report(mt, 'rw-net-65')->'texts'->>'state' = 'stopped' and jsonb_array_length(j) = 3 and j->2->>'same' = 'true' and j->2->'timing' = 'null'::jsonb, 'two numbers: the answers join, that phone keeps its own number, and Tim sees it as theirs');
  j := public.report_public_texts(tk2, 'rw-net-66', '{"stop": true}'); CHECK(j->'texts'->>'state' = 'stopped' and not exists (select 1 from public.report_texts where mobile_e164 in ('+642999999760', '+642999999761') and status <> 'stopped'), 'and its stop ends every number of theirs');
  -- a household: someone else's phone gave the email under another name and did not open the link
  j := pg_temp.rw_in('Rwhome', 'rw-house@example.com', 'rw-net-67'); perform public.report_public_more(pg_temp.rw_in('Rwson', 'rw-house@example.com', 'rw-net-68')->>'phone', 'rw-net-68', '{"timing": "soon"}'); j2 := pg_temp.rw_in('Rwhome', 'rw-house@example.com', 'rw-net-69'); perform public.report_public_more(j2->>'phone', 'rw-net-69', '{"timing": "year"}'); perform public.report_public_report_kept(j->>'token', 'rw-net-69', j2->>'phone');
  CHECK((select notes like '%not confirmed: another phone gave the email rw-house@example.com as Rwtest Rwson.%' and notes like '%confirmed since: another phone gave the email rw-house@example.com as Rwtest Rwhome.%' from public.leads where id = (select lead_id from public.report_signups where id = (j->>'id')::uuid)), 'only the phone that opened it is confirmed');

  -- F. a call from another phone, whatever state the lead is in
  delete from public.offer_hits where kind like 'report%';
  j := pg_temp.rw_in('Rwcall', 'rw-call@example.com', 'rw-net-70'); select * into s from public.report_signups where id = (j->>'id')::uuid; j2 := pg_temp.rw_in('Rwcaller', 'rw-call@example.com', 'rw-net-71', 'Rwpat'); tk2 := j2->>'phone'; update public.leads set notes = repeat('x', 15001) where id = s.lead_id;
  perform public.report_public_texts(tk2, 'rw-net-71', '{"call": true, "mobile": "029 9999 9770"}'); j3 := public.report_public_more(tk2, 'rw-net-71', '{"call": true, "address": "4 Rwcall Road, Rwvale"}');
  CHECK((select title = 'Call Rwtest. Another phone asked for a call too, not confirmed: Rwpat Rwcaller' and due_at <= now() and source = 'report_trail:1' from public.crm_tasks where lead_id = s.lead_id and done_at is null) and j3->'person'->>'repeat' = 'step' and (select length(notes) = 15001 from public.leads where id = s.lead_id), 'the follow-up already there comes forward, says it is not confirmed, and is still the follow-up; no room in the notes loses nothing');
  perform public.report_public_mailed((j2->>'id')::uuid, 'call', 'the sender said no'); j3 := pg_temp.rw_tim(s.lead_id); CHECK(j3->1->>'call_mail_error' = 'the sender said no' and j3->1->>'address' = '4 Rwcall Road, Rwvale' and j3->1->'texts'->'call'->>'mobile' = '029 9999 9770' and j3->1->>'email_typed' = 'rw-call@example.com' and j3->1->'email' = 'null'::jsonb, 'an email to Tim that failed is on the lead, with what the phone gave');
  j3 := public.report_public_more(tk2, 'rw-net-71', '{"call": true}'); CHECK(not (j3 ? 'call_new') and j3->'more'->>'call' = 'true', 'asked once');
  update public.crm_tasks set title = 'Tim''s own words', due_at = now() + interval '5 days', source = 'lead' where lead_id = s.lead_id and done_at is null; update public.report_signups set call_asked_at = now() - interval '20 days' where id = (j2->>'id')::uuid; update public.crm_tasks set created_at = now() - interval '30 days' where lead_id = s.lead_id;
  perform public.report_known_step(x) from public.report_signups x where x.id = (j2->>'id')::uuid; CHECK((select title = 'Tim''s own words' and due_at <= now() from public.crm_tasks where lead_id = s.lead_id and done_at is null), 'Tim''s own step keeps his words and comes forward');
  update public.crm_tasks set done_at = now() - interval '1 day' where lead_id = s.lead_id and done_at is null; perform public.report_known_step(x) from public.report_signups x where x.id = (j2->>'id')::uuid; CHECK((select title = 'Call Rwpat Rwcaller: asked on another phone, not confirmed' from public.crm_tasks where lead_id = s.lead_id and done_at is null), 'with no step there, one is made');
  update public.leads set notes = '' where id = s.lead_id; perform public.report_public_report_kept(j->>'token', 'rw-net-71', tk2); CHECK((select title = 'Call Rwpat Rwcaller: asked on another phone' from public.crm_tasks where lead_id = s.lead_id and done_at is null), 'and it says so, by name, once that phone opens the link');
  j2 := pg_temp.rw_in('Rwfile', 'rw-call@example.com', 'rw-net-72'); update public.leads set became_file_at = now() where id = s.lead_id; j3 := public.report_public_more(j2->>'phone', 'rw-net-72', '{"call": true}'); CHECK(j3->'person'->>'repeat' = 'file' and j3->'person'->>'step' = 'false', 'a lead that is a file gets no step from it, and Tim''s email says so');
  for n in 1 .. 14 loop perform public.report_public_more(j2->>'phone', 'rw-net-72', jsonb_build_object('address', n || ' Rwspam Road, Rwvale')); end loop; CHECK((select (length(notes) - length(replace(notes, 'Sales report, ', ''))) / length('Sales report, ') from public.leads where id = s.lead_id) = 10, 'at most ten lines a day');

  -- G. the robot guard and the limits
  select count(*) into n from public.report_signups;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwbot', 'email', 'rw-bot@example.com', 'stamp', stamp), 'rw-net-73', true); CHECK(j->>'reason' = 'spam' and (select count(*) from public.report_signups) = n, 'a robot: nothing kept');
  REFUSED(perform pg_temp.rw_in('Rwbad', 'a@b', 'rw-net-74'), 'Please check your email address', 'a bad email');
  for n in 1 .. 4 loop j := pg_temp.rw_in('Rwcap', 'rw-cap@example.com', 'rw-net-75' || n); end loop; CHECK(j->>'send' = 'false' and j->>'reason' = 'already_sent' and public.report_public_report(j->>'phone', 'rw-net-754')->>'ok' = 'true', 'a fourth email a day to one address is not sent; the report still opens');
  for n in 1 .. 6 loop j := pg_temp.rw_in('Rwnet', 'rw-net' || n || '@example.com', 'rw-net-76'); end loop; CHECK(j->>'reason' = 'busy_network', 'five sign-ups in ten minutes from one place');

  -- H. two goals joined, one sign-up confirmed: "Email not confirmed" only for an email that isn't
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwjoina', 'email', 'rw-goal@example.com', 'stamp', stamp), 'rw-net-74'); update public.leads set status = 'closed', closed_at = now(), closed_reason = 'other' where id = (select lead_id from public.report_signups where id = (j->>'id')::uuid);
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwjoinb', 'email', 'rw-goal@example.com', 'stamp', stamp), 'rw-net-75'); perform public.report_public_report(j2->>'token', 'rw-net-76'); select * into s2 from public.report_signups where id = (j2->>'id')::uuid;
  update public.report_signups set lead_id = s2.lead_id where id = (j->>'id')::uuid; perform set_config('request.jwt.claims', agent, true);
  CHECK((select count(*) = 2 and count(e->>'email_typed') = 0 from jsonb_array_elements(public.agent_report_follow()) e where e->>'lead_id' = s2.lead_id::text) and (select count(e->>'email_typed') = 0 from jsonb_array_elements(public.agent_report_signups(s2.lead_id)) e where e->>'another' = 'false'), 'the same email confirmed on the other one: nothing says it is not');
  CHECK((select array_agg(e->>'email_elsewhere') from jsonb_array_elements(public.agent_report_signups(s2.lead_id)) e where e->>'email_elsewhere' is not null) = array['rw-goal@example.com'], 'and the lead page can say where it is confirmed');
  update public.report_signups set email_ask = 'rw-goal2@example.com' where id = (j->>'id')::uuid; CHECK((select count(e->>'email_typed') = 1 from jsonb_array_elements(public.agent_report_follow()) e where e->>'lead_id' = s2.lead_id::text), 'an email that really is not confirmed still says so'); perform set_config('request.jwt.claims', '', true);

  -- I. two people, one email: Tim sees the second from the first tap, and nothing they give is put down as the first one's
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  j := pg_temp.rw_in('O''Rwtoné', 'rw-duo@example.com', 'rw-net-80', 'Rwjane'); mt := j->>'token'; tk := j->>'phone'; select * into s from public.report_signups where id = (j->>'id')::uuid;
  perform pg_temp.rw_in('o''rwtone', 'rw-duo@example.com', 'rw-net-81', 'RW jane'); CHECK((select coalesce(notes, '') not like '%another phone%' from public.leads where id = s.lead_id) and jsonb_array_length(pg_temp.rw_tim(s.lead_id)) = 1, 'the same name in other capitals, spaces and accents is the same person: nothing to say');
  j2 := pg_temp.rw_in('Rwtwo', 'rw-duo@example.com', 'rw-net-82', 'Rwbob'); tk2 := j2->>'phone'; j3 := pg_temp.rw_tim(s.lead_id);
  CHECK((select notes like 'Sales report, % not confirmed: another phone gave the email rw-duo@example.com as Rwbob Rwtwo.' from public.leads where id = s.lead_id) and j3->1->>'last_name' = 'Rwtwo' and j3->1 @> '{"another": true, "same": false, "other_name": true, "confirmed": false}', 'another name: a line and a row for Tim at once, with nothing else given');
  CHECK((j - 'id' - 'phone' - 'token' - 'send') = (j2 - 'id' - 'phone' - 'token' - 'send' - 'reason') or j2->'first_name' = 'null'::jsonb, 'and only the email''s greeting is any different');
  j3 := public.report_public_more(tk2, 'rw-net-82', '{"address": "8 Rwduo Street, Rwvale", "timing": "soon", "own": "here", "own_in": "Rwvale", "call": true}'); perform public.report_public_texts(tk2, 'rw-net-82', '{"call": true, "mobile": "029 9999 9781"}'); perform public.report_public_texts(tk2, 'rw-net-82', '{"suburbs": ["Rwhill"], "mobile": "029 9999 9780"}'); perform pg_temp.rw_text('+642999999780', 'rw-net-82');
  CHECK(j3->'person'->>'name' = 'Rwbob Rwtwo' and (select title like '%Rwbob Rwtwo%' from public.crm_tasks where lead_id = s.lead_id and done_at is null), 'the call email and the step name who asked');
  select jsonb_agg(x->>'last_name' order by o) into j3 from jsonb_array_elements(pg_temp.rw_page(s.contact_id)) with ordinality q(x, o); CHECK(j3 = '["O''Rwtoné", "Rwtwo"]'::jsonb, 'their own page (105): the sign-up, then the other name beside it');
  j := public.report_public_report(mt, 'rw-net-80'); j3 := public.report_public_report(tk, 'rw-net-80'); CHECK(j->>'ok' = 'true' and j->'first_name' = 'null'::jsonb and j3->>'first_name' = 'Rwjane' and public.report_public_report(tk2, 'rw-net-82')->>'first_name' = 'Rwbob', 'the emailed link greets nobody by name; each phone reads the name typed on it');
  j3 := public.report_public_report_kept(mt, 'rw-net-82', tk2); select * into s from public.report_signups where id = s.id; select * into s2 from public.report_signups where id = (j2->>'id')::uuid; select * into l from public.leads where id = s.lead_id;
  CHECK(j3->>'mine' = 'true' and j3->>'first_name' = 'Rwbob' and j3->'more' @> '{"address": true, "timing": "soon", "call": true}' and j3->'texts'->>'state' = 'on' and not (j3 ? 'mail'), 'when that phone opens the link it goes on with its own report, under its own name');
  CHECK(s.address = '' and s.timing is null and s.own_home is null and s.call_asked_at is null and l.property_id is null and l.said not like '%Rwduo%' and not exists (select 1 from public.report_texts where signup_id = s.id) and not exists (select 1 from public.crm_contact_methods where value_norm in ('02999999780', '02999999781')), 'its address, home, call and mobiles are nowhere on the first person');
  CHECK(l.notes like '%, confirmed since: another phone gave the email rw-duo@example.com as Rwbob Rwtwo. It gave the address 8 Rwduo Street, Rwvale, %asked Tim to call them.%' and l.notes not like '%, not confirmed%' and (select title like '%Rwbob Rwtwo' and title not like '%not confirmed%' from public.crm_tasks where lead_id = l.id and done_at is null), 'confirmed in the notes and on the step, by name');
  j3 := pg_temp.rw_tim(l.id); CHECK(j3->1 @> '{"last_name": "Rwtwo", "other_name": true, "confirmed": true, "same": false, "address": "8 Rwduo Street, Rwvale", "own_home": "in Rwvale"}' and j3->1->'texts'->>'mobile' = '029 9999 9780' and j3->1->'texts'->'call'->>'mobile' = '029 9999 9781', 'and everything it gave stays on its own row for Tim');
  j3 := public.report_public_more(tk2, 'rw-net-82', '{"consent": true}'); CHECK(j3->>'ok' = 'true' and not (select consent from public.report_signups where id = s.id) and (select consent and consent_words is not null from public.report_signups where id = s2.id), 'a yes to the market update is its own, never the first one''s');
  -- the same on a lead Tim has closed: he is told, by the name of whoever opened it, once
  j := pg_temp.rw_in('Rwshut', 'rw-shut2@example.com', 'rw-net-83', 'Rwjane'); select * into s from public.report_signups where id = (j->>'id')::uuid; j2 := pg_temp.rw_in('Rwshuttwo', 'rw-shut2@example.com', 'rw-net-84', 'Rwbob'); update public.leads set status = 'closed', closed_at = now(), closed_reason = 'other' where id = s.lead_id;
  j3 := public.report_public_report_kept(j->>'token', 'rw-net-84', j2->>'phone'); tr := array[public.report_public_notice(j2->>'phone')::text, ''];
  CHECK(j3->>'notice' = 'true' and tr[1]::jsonb @> '[{"name": "Rwbob Rwshuttwo", "lead_name": "Rwjane Rwshut", "email": "rw-shut2@example.com"}]' and jsonb_array_length(tr[1]::jsonb) = 1, 'a second name on a closed lead still reaches Tim, by the notice');
  perform public.report_public_mailed((tr[1]::jsonb->0->>'id')::uuid, 'closed', null); CHECK(jsonb_array_length(public.report_public_notice(j2->>'phone')) = 0 and (select status = 'closed' from public.leads where id = s.lead_id), 'once, and the lead stays closed');

  -- J. a stop is never lost, whoever gives a number next
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  j := pg_temp.rw_in('Rwstop', 'rw-stop@example.com', 'rw-net-85'); mt := j->>'token'; tk := j->>'phone'; select * into s from public.report_signups where id = (j->>'id')::uuid; perform public.report_public_report(mt, 'rw-net-86');
  perform public.report_public_texts(mt, 'rw-net-86', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9785"}'); perform pg_temp.rw_text('+642999999785', 'rw-net-86'); select * into q from public.report_texts where mobile_e164 = '+642999999785'; update public.text_log set created_at = created_at - interval '3 days' where to_norm = '+642999999785';
  j2 := pg_temp.rw_in('Rwstopnew', 'rw-stopnew@example.com', 'rw-net-87'); foreach mt in array array[tk, j2->>'phone'] loop perform public.report_public_texts(mt, 'rw-net-87', '{"suburbs": ["Rwhill"], "mobile": "029 9999 9786"}'); update public.text_log set created_at = created_at - interval '3 days' where to_norm = '+642999999786'; end loop;
  CHECK((select to_jsonb(x) = to_jsonb(q) from public.report_texts x where x.id = q.id), 'a phone that only typed the email gives another number: the confirmed person''s texts are as they were');
  CHECK((public.report_public_report(tk, 'rw-net-87')->'texts') = (public.report_public_report(j2->>'phone', 'rw-net-87')->'texts'), 'and it is told what a phone with a new email is told');
  mt := j->>'token'; perform public.report_public_texts(mt, 'rw-net-86', '{"stop": true}'); select * into q from public.report_texts where id = q.id; CHECK(q.status = 'stopped' and public.report_text_page_stopped('+642999999785'), 'they stop them');
  perform public.report_public_texts(tk, 'rw-net-87', '{"stop": true}'); perform public.report_public_texts(tk, 'rw-net-87', '{"suburbs": ["Rwvale", "Rwhill"], "mobile": "029 9999 9787"}');
  CHECK((select to_jsonb(x) = to_jsonb(q) from public.report_texts x where x.id = q.id) and q.consent_words is not null and q.consent_at is not null and public.report_text_page_stopped('+642999999785'), 'that phone gives one more number: the stop, the words and their time are all still there');
  perform public.report_public_report_kept(mt, 'rw-net-87', tk); CHECK((select to_jsonb(x) - 'by_mail' = to_jsonb(q) - 'by_mail' from public.report_texts x where x.id = q.id) and public.report_text_page_stopped('+642999999785'), 'and when it opens the link');
  -- a repeat's request with a stop, meeting one on the sign-up
  j2 := pg_temp.rw_in('Rwstop', 'rw-stop@example.com', 'rw-net-88'); perform public.report_public_texts(j2->>'phone', 'rw-net-88', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9788"}'); perform pg_temp.rw_text('+642999999788', 'rw-net-88'); perform public.report_public_texts(j2->>'phone', 'rw-net-88', '{"stop": true}'); perform public.report_public_report_kept(mt, 'rw-net-88', j2->>'phone');
  CHECK(public.report_text_page_stopped('+642999999788') and public.report_text_page_stopped('+642999999785'), 'a stop on another phone''s row is kept when the two are joined');
  -- their own number changed after a stop: the stop is kept as a note, until that number says yes again itself
  update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days'; j := pg_temp.rw_in('Rwswap', 'rw-swapnum@example.com', 'rw-net-89'); tk := j->>'phone'; perform public.report_public_texts(tk, 'rw-net-89', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9789"}'); perform pg_temp.rw_text('+642999999789', 'rw-net-89'); perform public.report_public_texts(tk, 'rw-net-89', '{"stop": true}');
  perform public.report_public_texts(tk, 'rw-net-89', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9790"}');
  CHECK(public.report_text_page_stopped('+642999999789') and not public.text_stopped('+642999999789') and (select body like 'Stopped on their report, % Said yes %: By tapping, you agree%' from public.text_log where to_norm = '+642999999789' and purpose = 'page_stop'), 'their own number changed after a stop: the stop, and what they had said yes to, are kept');
  j2 := pg_temp.rw_in('Rwlater', 'rw-later@example.com', 'rw-net-90'); update public.text_log set created_at = created_at - interval '3 days' where to_norm = '+642999999789' and status <> 'note'; perform public.report_public_texts(j2->>'phone', 'rw-net-90', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9789"}'); CHECK(public.report_text_page_stopped('+642999999789'), 'somebody else only typing it does not lift it');
  CHECK((select x.status = 'note' from public.text_log x where x.to_norm = '+642999999789' order by x.created_at desc, x.sent_at nulls first limit 1) and not exists (select 1 from public.text_log x where x.to_norm = '+642999999789' and x.status = 'queued'), 'and no text goes to it');
  update public.text_log set created_at = created_at - interval '1 minute' where to_norm = '+642999999789' and purpose = 'page_stop'; j3 := public.report_public_texts(tk, 'rw-net-89', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9789"}'); CHECK(j3->'texts'->>'state' = 'on' and j3->'send' = 'null'::jsonb and not public.report_text_page_stopped('+642999999789'), 'its own owner giving it again, on the report whose text it opened, does');

  -- K. the limits hold whatever is pressed, in whatever order: one place for a day, then one address from everywhere
  delete from public.offer_hits where kind like 'report%'; select count(*) into n from public.leads; snap := n::text; select count(*) into n from public.report_signups; ph := array[]::text[];
  for i in 1 .. 60 loop
    j := pg_temp.rw_form2(ph[cardinality(ph)], 'Rwloop', 'rw-loop' || i || '@example.com', 'rw-net-91'); if j ? 'phone' then ph := ph || (j->>'phone'); end if;
    j := public.report_public_text_email(ph[1 + i % cardinality(ph)], 'rw-net-91', 'rw-loopb' || i || '@example.com'); if j->>'reason' <> 'other_email' then ph[1] := 'moved'; end if;
    perform public.report_public_text_email(x, 'rw-net-91', (select email_ask from public.report_signups where token_hash = public.report_token_hash(x))) from unnest(ph[1:2]) x where i % 3 = 0;
    update public.offer_hits set at = at - interval '11 minutes' where net = public.offer_net('rw-net-91');
  end loop;
  CHECK(ph[1] <> 'moved' and (select count(*) from public.report_signups) - n <= 10 and (select count(*) from public.leads) - snap::int <= 10 and (select count(*) between 1 and 10 from public.offer_hits where kind = 'report_send' and net not like 'sig:%'), 'one place, 60 rounds of the form, another email and send it again: never more than the form''s ten sign-ups, leads or emails a day');
  out := out || '[' || (select count(*) from public.report_signups) - n || ' sign-ups, ' || (select count(*) from public.leads) - snap::int || ' leads, ' || (select count(*) from public.offer_hits where kind = 'report_send' and net not like 'sig:%') || ' emails] ';
  delete from public.offer_hits where kind like 'report%';
  for i in 1 .. 12 loop
    j := pg_temp.rw_in('Rwtarget', 'rw-target@example.com', 'rw-net-92' || i, case when i % 2 = 0 then 'Rwbob' else 'Rwtest' end); perform public.report_public_text_email(j->>'phone', 'rw-net-93' || i, 'rw-target@example.com'); perform pg_temp.rw_form2(j->>'phone', 'Rwtarget', 'rw-target@example.com', 'rw-net-94' || i);
  end loop;
  CHECK((select count(*) = 3 from public.offer_hits where kind = 'report_send' and net not like 'sig:%'), 'one address, from 36 places: three emails a day');

  -- L. a phone's own live texts stay on its report once it has opened the emailed link, and one stop there ends every number on the sign-up
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  -- signs up on a phone; the link is opened on a laptop, which asks with number A (tapped or not); the phone asks with B and taps its text; then the phone opens the link
  create function pg_temp.rw_nums(ln text, tapped boolean, opened boolean) returns jsonb language plpgsql as $f$
  declare a jsonb := pg_temp.rw_in(ln, 'rw-' || lower(ln) || '@example.com', 'rw-l-' || ln); k int := (select count(*) from public.report_signups); ma text := '029 9996 ' || (1000 + k); mb text := '029 9995 ' || (1000 + k); j jsonb;
  begin
    perform public.report_public_report(a->>'token', 'rw-ll-' || ln); perform public.report_public_texts(a->>'token', 'rw-ll-' || ln, jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', ma)); if tapped then perform pg_temp.rw_text(public.report_text_e164(ma), 'rw-ll-' || ln); end if;
    perform public.report_public_texts(a->>'phone', 'rw-l-' || ln, jsonb_build_object('suburbs', jsonb_build_array('Rwhill'), 'mobile', mb)); perform pg_temp.rw_text(public.report_text_e164(mb), 'rw-l-' || ln);
    if opened then j := public.report_public_report_kept(a->>'token', 'rw-l-' || ln, a->>'phone'); end if;
    return jsonb_build_object('id', a->>'id', 'phone', a->>'phone', 'link', a->>'token', 'a', ma, 'b', mb, 'ea', public.report_text_e164(ma), 'eb', public.report_text_e164(mb), 'j', j->'texts');
  end $f$;
  -- what is still on or waiting, on a sign-up and every phone of its email
  create function pg_temp.rw_live(x uuid) returns text language sql as $f$
    select coalesce(string_agg(t.mobile || ' ' || t.status, ', ' order by t.mobile), 'none') from public.report_texts t join public.report_signups s on s.id = t.signup_id where t.kind = 'sold' and t.status <> 'stopped' and (s.id = x or s.repeat_of = x) $f$;
  for i in 0 .. 3 loop
    j := pg_temp.rw_nums('Rwnum' || chr(97 + i), i % 2 = 0, true); lid := (j->>'id')::uuid; mt := case when i < 2 then j->>'phone' else j->>'link' end; j2 := public.report_public_report(j->>'phone', 'rw-net-100');
    CHECK(j->'j'->>'state' = 'on' and j->'j'->>'mobile' = j->>'b' and j->'j'->'suburbs' = '["Rwhill"]'::jsonb and j2->'texts'->>'state' = 'on' and j2->'texts'->>'mobile' = j->>'b', 'the phone still sees its own number once it has opened the link');
    j3 := public.report_public_texts(mt, 'rw-net-100', '{"stop": true}');
    CHECK(j3->'texts'->>'state' = 'stopped' and pg_temp.rw_live(lid) = 'none' and public.report_public_report(j->>'phone', 'rw-net-100')->'texts'->>'state' = 'stopped' and public.report_public_report(j->>'link', 'rw-net-100')->'texts'->>'state' = 'stopped', 'a stop there, from either code, ends every number on the sign-up');
    if pg_temp.rw_live(lid) <> 'none' then out := out || '[shown as ' || (j3->'texts'->>'state') || ', still going: ' || pg_temp.rw_live(lid) || '] '; end if;
    j3 := public.report_public_texts(j->>'phone', 'rw-net-100', '{"suburbs": ["Rwhill"]}'); CHECK(j3->'texts'->>'state' = 'on' and j3->'texts'->>'mobile' = j->>'b' and j3->'send' = 'null'::jsonb, 'and that phone turns its own on again at once, with no text');
  end loop;
  -- one of the two stopped by a STOP reply: the card shows the one that goes on, never "stopped"
  j := pg_temp.rw_nums('Rwnumr', true, true); perform public.text_stop_number(j->>'eb', 'reply', 'STOP'); j2 := public.report_public_report(j->>'phone', 'rw-net-101')->'texts'; CHECK(j2->>'state' = 'on' and j2->>'mobile' = j->>'a', 'its own number stopped by a reply: the card shows the other, still on');
  perform public.report_public_texts(j->>'phone', 'rw-net-101', '{"stop": true}'); CHECK(pg_temp.rw_live((j->>'id')::uuid) = 'none', 'and stops it');
  j := pg_temp.rw_nums('Rwnums', true, true); perform public.text_stop_number(j->>'ea', 'reply', 'STOP'); j2 := public.report_public_report(j->>'link', 'rw-net-101'); CHECK(j2->'texts'->>'state' = 'on' and j2->'texts'->>'hidden' = 'true' and position(j->>'b' in j2::text) = 0, 'on the link, with its number stopped by a reply: on, and the phone''s number not told');
  j3 := public.report_public_texts(j->>'link', 'rw-net-101', '{"suburbs": ["Rwvale", "Rwhill"]}'); CHECK(j3->>'ok' = 'true' and position(j->>'b' in j3::text) = 0 and (select suburbs = '{Rwvale,Rwhill}' from public.report_texts where mobile_e164 = j->>'eb'), 'its suburbs are changed there, and the number still not told');
  -- before the phone has opened the link: its stop is its own only; the link's ends both. Its text's link opens on its own code, before and after
  j := pg_temp.rw_nums('Rwnumu', true, false); perform public.report_public_texts(j->>'phone', 'rw-net-102', '{"stop": true}'); CHECK(pg_temp.rw_live((j->>'id')::uuid) = (j->>'a') || ' checked', 'a phone that only typed the email stops its own number, and no other');
  j := pg_temp.rw_nums('Rwnumv', true, false); perform public.report_public_texts(j->>'link', 'rw-net-102', '{"stop": true}'); CHECK(pg_temp.rw_live((j->>'id')::uuid) = 'none', 'the link''s stop ends the phone''s number too');
  j := pg_temp.rw_nums('Rwnumw', false, true); perform public.report_text_queue((select id from public.report_texts where mobile_e164 = j->>'eb'), j->>'eb', 'Rw', 'report_sold', 'rw', null); j2 := pg_temp.rw_text(j->>'eb', 'rw-net-103');
  CHECK(j2->>'token' = j->>'phone' and j2->'texts'->>'state' = 'on' and j2->'texts'->>'mobile' = j->>'b', 'its next text opens its own report, on its own code');
  j3 := pg_temp.rw_text(j->>'ea', 'rw-net-103'); CHECK(j3->'texts'->>'state' = 'on', 'and the other number''s text, tapped, says on'); perform public.report_public_texts(j->>'phone', 'rw-net-103', '{"stop": true}'); CHECK(pg_temp.rw_live((j->>'id')::uuid) = 'none', 'one stop still ends both');
  -- a lead Tim closed, then the form again with the same email and name: a stop on either report ends both; never one under another name
  for i in 0 .. 1 loop
    j := pg_temp.rw_nums('Rwolder' || chr(97 + i), true, true); update public.leads set status = 'closed', closed_reason = 'not_selling', closed_at = now() where id = (select lead_id from public.report_signups where id = (j->>'id')::uuid);
    j2 := pg_temp.rw_in('Rwolder' || chr(97 + i), 'rw-rwolder' || chr(97 + i) || '@example.com', 'rw-net-10' || (6 + i)); perform public.report_public_report_kept(j2->>'token', 'rw-net-10' || (6 + i), j2->>'phone');
    perform public.report_public_texts(j2->>'phone', 'rw-net-10' || (6 + i), jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', '029 9983 000' || i)); perform pg_temp.rw_text('+64299983000' || i, 'rw-net-10' || (6 + i));
    j3 := pg_temp.rw_in('Rwpartner', 'rw-rwolder' || chr(97 + i) || '@example.com', 'rw-net-108' || i); perform public.report_public_report_kept(j2->>'token', 'rw-net-108' || i, j3->>'phone');
    perform public.report_public_texts(j3->>'phone', 'rw-net-108' || i, jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', '029 9982 000' || i)); perform pg_temp.rw_text('+64299982000' || i, 'rw-net-108' || i);
    CHECK((j2->>'id') <> (j->>'id') and (select repeat_of is null from public.report_signups where id = (j2->>'id')::uuid) and pg_temp.rw_live((j->>'id')::uuid) <> 'none' and (select count(*) = 2 from public.report_texts where status = 'checked' and mobile_e164 in ('+64299983000' || i, '+64299982000' || i)), 'the form again after the lead was closed is a sign-up of its own, both with texts on');
    j3 := public.report_public_texts(case when i = 0 then j2 else j end->>'phone', 'rw-net-109', '{"stop": true}');
    CHECK(j3->'texts'->>'state' = 'stopped' and pg_temp.rw_live((j->>'id')::uuid) = 'none' and (select status = 'stopped' from public.report_texts where mobile_e164 = '+64299983000' || i) and (select status = 'checked' from public.report_texts where mobile_e164 = '+64299982000' || i), 'a stop on either ends both, and not the texts of someone else with that email');
  end loop;
  -- a number from a phone that never opened its link, stopped there, on a closed lead: typed on the next sign-up of that email and name it is nobody's proven
  -- number, so nothing goes on and nothing says it was checked. One the link gave, or whose phone opened the link, is theirs: on again at once
  for i in 0 .. 1 loop
    j := pg_temp.rw_nums('Rwprove' || chr(97 + i), true, i = 1); perform public.report_public_texts(j->>'phone', 'rw-net-109a' || i, '{"stop": true}'); perform public.report_public_texts(j->>'link', 'rw-net-109a' || i, '{"stop": true}'); update public.leads set status = 'closed', closed_reason = 'not_selling', closed_at = now() where id = (select lead_id from public.report_signups where id = (j->>'id')::uuid);
    update public.text_log set created_at = created_at - interval '2 days' where to_norm in (j->>'ea', j->>'eb');
    j2 := pg_temp.rw_in('Rwprove' || chr(97 + i), 'rw-rwprove' || chr(97 + i) || '@example.com', 'rw-net-109b' || i); perform public.report_public_report_kept(j2->>'token', 'rw-net-109b' || i, j2->>'phone');
    j3 := public.report_public_texts(j2->>'phone', 'rw-net-109b' || i, jsonb_build_object('call', true, 'mobile', j->>'b')); CHECK((j3->>'checked')::boolean = (i = 1), 'the phone''s number on a new sign-up, for a call: checked only if that phone opened the link');
    update public.text_log set created_at = created_at - interval '2 days' where to_norm = j->>'eb';
    j3 := public.report_public_texts(j2->>'phone', 'rw-net-109b' || i, jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', j->>'b')); CHECK(j3->'texts'->>'state' = case i when 1 then 'on' else 'waiting' end and not exists (select 1 from public.text_log where to_norm = j->>'eb' and status in ('sending', 'sent') and created_at > now() - interval '1 minute' and ref_id in (select id from public.report_texts where signup_id = (j2->>'id')::uuid)), 'and for the sale texts: on only then, and no text goes');
    if i = 0 then j3 := public.report_public_texts(j2->>'phone', 'rw-net-109b' || i, jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', j->>'a')); CHECK(j3->'texts'->>'state' = 'on', 'the number given through the link is theirs: on at once'); end if;
  end loop;
  -- the same on the one sign-up: the link's holder types the number that phone gave and stopped. And a sale texts sign-up from before 110, where
  -- nothing says which phone opened the link
  j := pg_temp.rw_nums('Rwprovec', true, false); perform public.report_public_texts(j->>'phone', 'rw-net-109c', '{"stop": true}'); update public.text_log set created_at = created_at - interval '2 days' where to_norm in (j->>'ea', j->>'eb');
  j3 := public.report_public_texts(j->>'link', 'rw-net-109d', jsonb_build_object('call', true, 'mobile', j->>'b')); CHECK(j3->>'checked' is distinct from 'true', 'the link''s holder types the phone''s stopped number for a call: not checked');
  update public.text_log set created_at = created_at - interval '2 days' where to_norm = j->>'eb'; j3 := public.report_public_texts(j->>'link', 'rw-net-109d', jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', j->>'b'));
  CHECK(j3->'texts'->>'state' is distinct from 'on' and j3->'send' is not distinct from 'null'::jsonb and not exists (select 1 from public.report_texts where mobile_e164 = j->>'eb' and status = 'checked'), 'nor for the sale texts: nothing goes on, and no text goes');
  j3 := public.report_public_texts(j->>'phone', 'rw-net-109c', '{"suburbs": ["Rwvale"]}'); CHECK(j3->'texts'->>'state' = 'on' and j3->'texts'->>'mobile' = j->>'b', 'the phone itself turns its own on again at once');
  j := pg_temp.rw_in('Rwproved', 'rw-proved@example.com', 'rw-net-109e'); perform public.report_public_texts(j->>'phone', 'rw-net-109e', '{"suburbs": ["Rwvale"], "mobile": "029 9981 0001"}'); perform pg_temp.rw_text('+642999810001', 'rw-net-109e'); perform public.report_public_texts(j->>'phone', 'rw-net-109e', '{"stop": true}'); perform public.report_public_report(j->>'token', 'rw-net-109f');
  update public.report_signups set instant_at = null, phone_says = null, email = 'rw-proved@example.com' where id = (j->>'id')::uuid; update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999810001'; update public.leads set status = 'closed', closed_reason = 'not_selling', closed_at = now() where id = (select lead_id from public.report_signups where id = (j->>'id')::uuid);
  j2 := pg_temp.rw_in('Rwproved', 'rw-proved@example.com', 'rw-net-109g'); perform public.report_public_report_kept(j2->>'token', 'rw-net-109g', j2->>'phone'); j3 := public.report_public_texts(j2->>'phone', 'rw-net-109g', '{"suburbs": ["Rwvale"], "mobile": "029 9981 0001"}');
  CHECK(j2->>'id' <> j->>'id' and j3->'texts'->>'state' = 'waiting' and j3->'send' = 'null'::jsonb, 'a stopped number on a sale texts sign-up from before 110 is not taken as proven either');
  -- that phone's own code, on its own sign-up from before 110: another number, then back to the first, is on at once
  j := pg_temp.rw_in('Rwprovee', 'rw-provee@example.com', 'rw-net-109h'); perform public.report_public_texts(j->>'phone', 'rw-net-109h', '{"suburbs": ["Rwvale"], "mobile": "029 9981 0002"}'); perform pg_temp.rw_text('+642999810002', 'rw-net-109h'); perform public.report_public_report_kept(j->>'token', 'rw-net-109h', j->>'phone');
  update public.report_signups set instant_at = null, phone_says = null, email = 'rw-provee@example.com' where id = (j->>'id')::uuid; perform public.report_public_texts(j->>'phone', 'rw-net-109h', '{"suburbs": ["Rwvale"], "mobile": "029 9981 0003"}'); update public.text_log set created_at = created_at - interval '2 days' where to_norm like '+64299981000%';
  j3 := public.report_public_texts(j->>'phone', 'rw-net-109h', '{"suburbs": ["Rwvale"], "mobile": "029 9981 0002"}'); CHECK(j3->'texts'->>'state' = 'on' and j3->'send' = 'null'::jsonb, 'a phone goes back to its own checked number on a sign-up from before 110: on at once');
  -- the same for a call: a number given through the link does not take the place of the phone's own
  j := pg_temp.rw_in('Rwnumc', 'rw-numc@example.com', 'rw-net-104'); perform public.report_public_report(j->>'token', 'rw-net-105'); perform public.report_public_texts(j->>'token', 'rw-net-105', '{"call": true, "mobile": "029 9994 0001"}'); perform public.report_public_texts(j->>'phone', 'rw-net-104', '{"call": true, "mobile": "029 9994 0002"}'); perform public.report_public_report_kept(j->>'token', 'rw-net-104', j->>'phone');
  CHECK(public.report_public_texts(j->>'phone', 'rw-net-104', '{"call": true}')->>'mobile' = '029 9994 0002' and public.report_public_report(j->>'phone', 'rw-net-104')->'texts'->>'call_mobile' = '029 9994 0002', 'a call asked for on the phone uses the phone''s own number');

  -- M. the texts card counts with the forms: ten a day from one network, and 20 from one IPv6 /48
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days'; ph := array[]::text[];
  for i in 1 .. 45 loop ph := ph || (pg_temp.rw_in('Rwsaved', 'rw-saved' || i || '@example.com', 'rw-saved-' || i)->>'phone'); if i % 9 = 0 then delete from public.offer_hits where kind like 'report%'; end if; end loop;
  update public.report_signups set created_at = created_at - interval '9 days', instant_at = instant_at - interval '9 days', opened_at = opened_at - interval '9 days', last_opened_at = last_opened_at - interval '9 days', email_asked_at = email_asked_at - interval '9 days' where last_name = 'Rwsaved';
  delete from public.offer_hits where kind like 'report%'; tr := array[]::text[]; snap := '';
  for d in 1 .. 3 loop
    n := 0;
    for i in 1 .. 72 loop   -- every 20 minutes, by every way there is
      mt := '02' || (29990000 + d * 100 + i);
      j := case i % 4 when 0 then public.report_public_text_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwpress', 'mobile', mt, 'suburbs', jsonb_build_array('Rwvale'), 'stamp', stamp), 'rw-net-110')
        when 1 then public.report_public_texts(ph[1 + (i + d * 72) % 45], 'rw-net-110', jsonb_build_object('call', true, 'mobile', mt)) else public.report_public_texts(ph[1 + (i + d * 72) % 45], 'rw-net-110', jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', mt)) end;
      if j ? 'send' and j->'send' <> 'null'::jsonb then n := n + 1; perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rwp-' || d || '-' || i, null); end if;
      if i % 4 = 1 and not (j->>'ok' = 'true' and j->>'mobile' = mt) then snap := 'a call was lost'; end if;
      update public.offer_hits set at = at - interval '20 minutes' where kind like 'report%'; update public.text_log set created_at = created_at - interval '20 minutes' where created_at > now() - interval '9 days';
    end loop;
    tr := tr || n::text;
  end loop;
  CHECK((select bool_and(x::int between 1 and 10) from unnest(tr) x), 'one network, 45 saved codes, 216 presses over three days: never more than ten texts a day'); out := out || '[texts a day: ' || array_to_string(tr, ', ') || '] '; CHECK(snap = '', 'and every call was kept for Tim');
  delete from public.offer_hits where kind like 'report%'; insert into public.offer_hits (kind, net, at) select 'report_signup', public.offer_net('rw-net-111'), now() - interval '1 hour' from generate_series(1, 10);
  CHECK(public.report_public_texts(ph[1], 'rw-net-111', '{"suburbs": ["Rwhill"], "mobile": "029 9993 0001"}') - 'texts' @> '{"ok": false, "reason": "busy_texts"}'::jsonb and not exists (select 1 from public.report_texts where mobile_e164 = '+642999930001'), 'past it: try again tomorrow, and nothing kept');
  j := public.report_public_texts(ph[1], 'rw-net-111', '{"call": true, "mobile": "029 9993 0002"}'); CHECK(j->>'ok' = 'true' and j->'send' = 'null'::jsonb and j->>'mobile' = '029 9993 0002', 'a call past it is kept, with no text');
  delete from public.offer_hits where kind like 'report%'; n := 0;
  for i in 1 .. 25 loop j := public.report_public_texts(ph[10 + i], 'rw-net-112-' || i, jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', '029 9992 ' || (1000 + i), 'wide', '2001:db8:9::/48')); if j ? 'send' and j->'send' <> 'null'::jsonb then n := n + 1; end if; end loop;
  CHECK(n = 20, 'one IPv6 /48, 25 of its networks: 20 texts a day, as the form');
  -- an open home on one wifi: each person signs up and gives a mobile inside the report. Nobody is stopped before the form stops them
  delete from public.offer_hits where kind like 'report%'; n := 0;
  for i in 1 .. 11 loop
    j := pg_temp.rw_in('Rwopenhome', 'rw-openhome' || i || '@example.com', 'rw-net-113');
    if j->>'ok' = 'true' then j2 := public.report_public_texts(j->>'phone', 'rw-net-113', jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', '029 9991 ' || (1000 + i))); if j2 ? 'send' and j2->'send' <> 'null'::jsonb then n := n + 1; end if; end if;
    update public.offer_hits set at = at - interval '15 minutes' where kind like 'report%'; update public.report_signups set created_at = created_at - interval '15 minutes' where last_name = 'Rwopenhome';
  end loop;
  CHECK(n = 10 and j->>'reason' = 'busy_network', 'an open home on one wifi: ten sign up and all ten get their text; the eleventh is stopped by the form');
  delete from public.offer_hits where kind like 'report%'; n := 0; for i in 1 .. 4 loop j := pg_temp.rw_in('Rwquick', 'rw-quick' || i || '@example.com', 'rw-net-114'); j2 := public.report_public_texts(j->>'phone', 'rw-net-114', jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', '029 9990 ' || (1000 + i))); if j2 ? 'send' and j2->'send' <> 'null'::jsonb then n := n + 1; end if; end loop;
  CHECK(n = 4 and pg_temp.rw_in('Rwquick', 'rw-quickfive@example.com', 'rw-net-114')->>'ok' = 'true', 'four in the same few minutes, and a fifth still signs up');
  j2 := public.report_public_texts(j->>'phone', 'rw-net-114', '{"suburbs": ["Rwvale"], "mobile": "029 9990 2000"}'); CHECK(j2->>'reason' = 'busy_texts', 'a second number from the same sign-up counts like one more form');

  -- N. a number stopped on the page, typed by someone else: nothing goes to it, and their screen is any number's
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  j := pg_temp.rw_in('Rwheld', 'rw-held@example.com', 'rw-net-120'); tk := j->>'phone'; perform public.report_public_texts(tk, 'rw-net-120', '{"suburbs": ["Rwvale"], "mobile": "029 9989 0001"}'); perform pg_temp.rw_text('+642999890001', 'rw-net-120'); perform public.report_public_texts(tk, 'rw-net-120', '{"stop": true}');
  update public.text_log set created_at = created_at - interval '40 days' where to_norm = '+642999890001';
  -- everything a phone is told that types this number on the card, and for a call; then another phone that asks for a call first
  create function pg_temp.rw_types(ln text, mob text) returns text language plpgsql as $f$
  declare a jsonb := pg_temp.rw_in(ln, 'rw-' || lower(ln) || '@example.com', 'rw-t-' || ln); r jsonb := '[]'; x jsonb; card jsonb := jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', mob); ring jsonb := jsonb_build_object('call', true, 'mobile', mob);
  begin
    foreach x in array array[card, jsonb_build_object('suburbs', jsonb_build_array('Rwhill'), 'mobile', mob), '{"stop": true}', card, ring]::jsonb[] loop r := r || jsonb_build_array(public.report_public_texts(a->>'phone', 'rw-t-' || ln, x) - 'send'); end loop;
    r := r || jsonb_build_array(public.report_public_report(a->>'phone', 'rw-t-' || ln)->'texts'); update public.text_log set created_at = created_at - interval '3 days' where to_norm = public.report_text_e164(mob);
    a := pg_temp.rw_in(ln || 'b', 'rw-' || lower(ln) || 'b@example.com', 'rw-t-' || ln); foreach x in array array[ring, card]::jsonb[] loop r := r || jsonb_build_array(public.report_public_texts(a->>'phone', 'rw-t-' || ln, x) - 'send'); end loop;
    return replace((r || jsonb_build_array(public.report_public_report(a->>'phone', 'rw-t-' || ln)->'texts'))::text, mob, 'MOBILE');
  end $f$;
  tr := array[pg_temp.rw_types('Rwany', '029 9989 0002'), pg_temp.rw_types('Rwstoppedno', '029 9989 0001')]; CHECK(tr[1] = tr[2] and tr[1] like '%"texted": true%' and tr[1] like '%"already_texted": true%' and tr[1] like '%texted_today%', 'typing a stopped number, and any other: every answer is the same');
  if tr[1] <> tr[2] then out := out || E'\n[A] ' || tr[1] || E'\n[B] ' || tr[2] || E'\n'; end if;
  CHECK((select count(*) = 2 from public.text_log where to_norm = '+642999890002' and status = 'queued') and not exists (select 1 from public.text_log where to_norm = '+642999890001' and status = 'queued'), 'texts to the other number, and none to the stopped one');
  j2 := pg_temp.rw_tim((select lead_id from public.report_signups where last_name = 'Rwstoppedno'))->0->'texts'; CHECK(j2->'sent'->0->>'status' = 'note' and j2->'sent'->0->>'body' = 'No text went: whoever has this number has stopped these texts.', 'and Tim can see that none went');
  j2 := public.report_public_texts(tk, 'rw-net-120', '{"suburbs": ["Rwvale"], "mobile": "029 9989 0001"}'); CHECK(j2->'texts'->>'state' = 'on' and j2->'send' = 'null'::jsonb and not public.report_text_page_stopped('+642999890001'), 'its own owner turns them on again from their own report, at once');
  -- on their other phone, which has its own number, and has opened the link; then after Tim's "Turn texts back on"
  j3 := pg_temp.rw_in('Rwheld', 'rw-held@example.com', 'rw-net-121'); perform public.report_public_texts(j3->>'phone', 'rw-net-121', '{"suburbs": ["Rwvale"], "mobile": "029 9989 0003"}'); perform public.report_public_report_kept(j->>'token', 'rw-net-121', j3->>'phone'); perform public.report_public_texts(tk, 'rw-net-120', '{"stop": true}');
  update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999890001';
  j2 := public.report_public_texts(j3->>'phone', 'rw-net-121', '{"suburbs": ["Rwhill"], "mobile": "029 9989 0001"}'); CHECK(j2->'texts'->>'state' = 'waiting' and j2->'send' = 'null'::jsonb, 'but not from another phone of that email while the first has not opened its link: nothing goes on, and no text goes');
  perform public.report_public_texts(tk, 'rw-net-120', '{"stop": true}'); select * into q from public.report_texts where signup_id = (j->>'id')::uuid and kind = 'sold';
  perform set_config('request.jwt.claims', agent, true); j2 := public.agent_report_text_start((j->>'id')::uuid, public.report_text_stop_mark(q.mobile_e164, q.stopped_at)); perform set_config('request.jwt.claims', '', true);
  CHECK(j2->>'ok' = 'true' and public.report_public_report(tk, 'rw-net-120')->'texts'->>'state' = 'on', 'Tim turns them back on: on');
  j2 := public.report_public_texts(pg_temp.rw_in('Rwnewheld', 'rw-newheld@example.com', 'rw-net-122')->>'phone', 'rw-net-122', '{"suburbs": ["Rwvale"], "mobile": "029 9989 0001"}'); CHECK(j2->'send'->>'to' = '+642999890001', 'and then a new sign-up that types it is texted, as any number');

  -- O. the smaller ones
  j := pg_temp.rw_in('Rwsub', 'rw-sub@example.com', 'rw-net-130'); tk := j->>'phone'; mt := j->>'token'; perform public.report_public_texts(tk, 'rw-net-130', '{"suburbs": ["Rwvale"], "mobile": "029 9988 0001"}'); perform pg_temp.rw_text('+642999880001', 'rw-net-130'); j2 := public.report_public_report(tk, 'rw-net-130');
  perform public.report_public_report(mt, 'rw-net-131'); j3 := public.report_public_texts(mt, 'rw-net-131', '{"suburbs": ["Rwhill", "Rwvale"]}'); CHECK(j3->'texts'->'suburbs' = '["Rwhill", "Rwvale"]'::jsonb and (select suburbs = '{Rwhill,Rwvale}' from public.report_texts where mobile_e164 = '+642999880001'), 'suburbs changed through the link: changed');
  CHECK(public.report_public_report(tk, 'rw-net-130') = j2, 'and the phone that only typed the email is not shown it'); j3 := public.report_public_texts(tk, 'rw-net-130', '{"suburbs": ["Rwvale"]}'); CHECK(j3->'texts' = j2->'texts' and (select suburbs = '{Rwvale}' from public.report_texts where mobile_e164 = '+642999880001'), 'its own change is the one that counts from then on');
  perform public.report_public_texts(mt, 'rw-net-131', '{"suburbs": ["Rwhill"]}'); CHECK(public.report_public_report_kept(mt, 'rw-net-130', tk)->'texts'->'suburbs' = '["Rwhill"]'::jsonb and public.report_public_report(tk, 'rw-net-130')->'texts'->'suburbs' = '["Rwhill"]'::jsonb, 'once it opens the link itself it is shown');
  j := pg_temp.rw_in('Easton', 'rw-ann@example.com', 'rw-net-132', 'Ann'); j2 := pg_temp.rw_in('Aston', 'rw-ann@example.com', 'rw-net-133', 'Anne'); CHECK((select public.report_other(x) from public.report_signups x where x.id = (j2->>'id')::uuid), 'Ann Easton is not Anne Aston');
  j := pg_temp.rw_nums('Rwcomp', true, false); lid := (select lead_id from public.report_signups where id = (j->>'id')::uuid); j2 := pg_temp.rw_tim(lid)->1; perform public.report_public_report_kept(j->>'link', 'rw-net-134', j->>'phone'); j3 := pg_temp.rw_tim(lid)->1;
  CHECK(j2->>'companion' = 'true' and j3->>'companion' = 'true' and j2->'texts'->>'mobile' = j->>'b' and (select notes like '%: another number from the phone that signed up. It gave the mobile ' || (j->>'b') || ', checked by text.%' and notes not like '%another phone%' and notes not like '%not confirmed%' from public.leads where id = lid), 'the phone''s own number beside the link''s: Tim is told it is another number from the phone that signed up');

  -- ── what the table itself refuses ──
  REFUSED(insert into public.report_signups (token_hash, first_name, last_name, via, net_hash) values (repeat('a', 64), 'Rwtest', 'Rwnone', 'online', repeat('b', 64)), 'report_signups_reach_check', 'a form sign-up with no email at all');
  REFUSED(update public.report_signups set lead_id = lid where last_name = 'Rwfile', 'report_signups_instant_check', 'a repeat with a lead');
  REFUSED(update public.report_signups set phone_says = '[]' where last_name = 'Rwtypb', 'report_signups_instant_check', 'answers that are not a list of answers');
  REFUSED(perform public.report_signup_join((select id from public.report_signups where last_name = 'Rwfile')), 'A repeat has no lead', 'joining a repeat');

  out := case when bad = 0 then 'all ' || good || ' checks passed' else 'PROBLEMS: ' || bad || ' of ' || (good + bad) || ': ' || coalesce((select string_agg(x, '; ') from regexp_split_to_table(out, '; ') x where x ~ '(IS WRONG|WAS ALLOWED|FAILED IN OTHER WORDS)'), '') end || E'\n' || out;   -- what is wrong comes first, so a shortened answer still names it
  raise exception 'ROLLBACK %', out;
end $t$;
