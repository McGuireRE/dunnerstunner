-- Rollback test for migration 079 (tests/address-questions-rollback.js puts the migration inside the block). One statement applies it, runs
-- the checks and then raises, which undoes it all: nothing is kept. Lower case reads as expected; CAPITALS or "false" mean something was
-- wrong; the first line counts them. Everything it adds is invented (people named Rbtest, suburbs Rbvale and Rbhill, mobiles 029 9999
-- 97xx). Nothing is texted or emailed: the database only hands texts to the door, which never sees these. It locks the sign-ups' table and
-- the settings row while it runs (a few seconds). On live: run it at a quiet time, away from 9:45 to 10:30am (the day's texts) and from each
-- quarter hour (:00, :15, :30 and :45, when the replies are read): five minutes past one is a good time. It waits at most 3 seconds for any
-- lock, then stops with everything as it was ("canceling statement due to lock timeout"): run it again a few minutes later.
do $t$
declare out text := ''; j jsonb; j2 jsonb; ok boolean; v text; good text; r record; s public.report_signups; l public.leads; l2 public.leads; today date := (now() at time zone 'Pacific/Auckland')::date;
  t0 timestamptz; tk text; n int; steps text; tks text[] := '{}'; big text; who text;
  three text[] := array['report_public_more', 'report_texts_page', 'agent_report_signups'];
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  others_before text; others_after text; meta_before text; meta_after text; trg_before text; trg_after text; pol_before text; pol_after text; signups_before text; signups_after text; rows_before text; rows_after text; cols int;
begin
  perform set_config('lock_timeout', '3s', true);   -- first, for this block only: never sit in front of a sign-up, a STOP or Tim
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected, so nothing was run'; end if;
  if exists (select 1 from information_schema.columns c where c.table_schema = 'public' and c.table_name = 'report_signups' and c.column_name in ('own_home', 'own_away')) then raise exception 'STOPPED: 079 is here already'; end if;
  -- the three it changes must be exactly the bodies 079 was written from (078's): stop at once if not
  if exists (select 1 from (values __MD5S__) x(n, m)
      where (select string_agg(md5(p.prosrc), ',') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = x.n) is distinct from x.m) then
    raise exception 'STOPPED: one of the functions is not the body 079 was written from, so nothing was run'; end if;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all(three);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_before
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(three);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg_before from pg_trigger where not tgisinternal;
  select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) into pol_before from pg_policies x;
  select count(*) into cols from information_schema.columns c where c.table_schema = 'public';
  select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into signups_before from public.report_signups x;
  select md5(coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.report_texts x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.text_log x), '')
    || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.leads x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.crm_contacts x), '')) into rows_before;

  $mig$__MIGRATION__$mig$;

  -- ── what it changes, and what it leaves ──
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all(three);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_after
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(three);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg_after from pg_trigger where not tgisinternal;
  select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) into pol_after from pg_policies x;
  select md5(coalesce(string_agg((to_jsonb(x) - array['own_home', 'own_away'])::text, '|' order by x.id), '')) into signups_after from public.report_signups x;
  select md5(coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.report_texts x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.text_log x), '')
    || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.leads x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.crm_contacts x), '')) into rows_after;
  out := out || 'no other function changed, none added: ' || (others_before = others_after) || '; the same three, with their owner, grants and security: ' || (meta_before = meta_after)
    || '; no trigger or policy changed: ' || (trg_before = trg_after and pol_before = pol_after) || '; two columns and no more: ' || ((select count(*) from information_schema.columns c where c.table_schema = 'public') = cols + 2)
    || '; every sign-up as it was, with neither answered: ' || (signups_before = signups_after and not exists (select 1 from public.report_signups where own_home is not null or own_away is not null))
    || '; requests, texts, leads and people untouched: ' || (rows_before = rows_after) || E';\n';

  -- ── room to work in: texting on, nothing counted against the day, two invented suburbs ──
  update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id;
  update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  delete from public.offer_hits where kind like 'report%';
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values
    ('Rbvale', today - 3, 612000, 'other', '21 Rbexample Street', 24, now() - interval '3 hours'), ('Rbhill', today - 5, 700000, 'other', '1 Rbhill Road', 10, now() - interval '3 hours');
  delete from public.report_cache where id = 1; perform public.report_cache_fresh();
  good := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint);
  -- five who signed up by text and have tapped their first link (their person and lead are made by the tap)
  for n in 1 .. 5 loop
    j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbask' || chr(96 + n), 'mobile', '029 9999 970' || n, 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-aq-net-' || n);
    perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-aq-' || n, null);
    j := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-aq-net-' || n); tks := tks || (j->>'token');
  end loop;
  out := out || 'the page is told neither is answered yet, and no address: ' || (j->'more' = '{"call": false, "off": false, "email": false, "own": null, "away": null, "address": false}'::jsonb) || E';\n';

  -- ── do they own a home ──
  tk := tks[1]; select * into s from public.report_signups where mobile_norm = '02999999701'; select * into l from public.leads where id = s.lead_id;
  select string_agg(to_jsonb(x)::text, '|' order by x.id) into steps from public.crm_tasks x where x.lead_id = l.id;
  select to_jsonb(x)::text into who from public.crm_contacts x where x.id = s.contact_id;
  j := public.report_public_more(tk, 'rb-aq-net-1', '{"own": "here", "own_in": "Rbvale"}');
  select * into s from public.report_signups where id = s.id; select * into l2 from public.leads where id = l.id;
  out := out || 'yes, in the suburb asked about: kept, one plain line in the lead''s words: ' || (j->>'ok' = 'true' and s.own_home = 'in Rbvale' and s.own_away is null and l2.said like l.said || ' %: Owns a home in Rbvale.' and l2.said !~ '\.\.') || '; ';
  out := out || 'its answer says answered, never the suburb: ' || (j->'more'->>'own' = 'here' and j->'more'->'away' = 'null'::jsonb and j->'more'->>'address' = 'false' and j::text !~ 'Rbvale' and not j ? 'call_new') || '; ';
  v := l2.said; j := public.report_public_more(tk, 'rb-aq-net-1', '{"own": "here", "own_in": "Rbvale"}');
  out := out || 'the same again: no second line: ' || (j->>'ok' = 'true' and (select said = v from public.leads where id = l.id)) || '; ';
  j := public.report_public_more(tk, 'rb-aq-net-1', '{"own": "elsewhere"}'); select said into v from public.leads where id = l.id;
  ok := j->'more'->>'own' = 'elsewhere' and v like l2.said || ' %: Owns a home elsewhere in Dunedin.' and (select own_home = 'elsewhere' from public.report_signups where id = s.id);
  j := public.report_public_more(tk, 'rb-aq-net-1', '{"own": "no"}');
  ok := ok and j->'more'->>'own' = 'no' and (select said like v || ' %: Doesn''t own a home in Dunedin.' from public.leads where id = l.id) and (select own_home = 'no' from public.report_signups where id = s.id);
  out := out || 'changed, twice: the last one kept, a line each time: ' || ok || '; ';
  select said into v from public.leads where id = l.id; j := public.report_public_more(tk, 'rb-aq-net-1', '{"away": "yes"}');
  ok := j->'more'->>'away' = 'yes' and j->'more'->>'own' = 'no' and (select said like v || ' %: Owns a home outside Dunedin.' from public.leads where id = l.id);
  j := public.report_public_more(tk, 'rb-aq-net-1', '{"away": "no"}');
  ok := ok and j->'more'->>'away' = 'no' and (select said like '%: Doesn''t own a home outside Dunedin.' from public.leads where id = l.id) and (select own_home = 'no' and own_away = 'no' from public.report_signups where id = s.id);
  out := out || 'somewhere else, yes then no: ' || ok || '; ';
  select * into l2 from public.leads where id = l.id;
  out := out || 'whatever they answered, only the lead''s words changed (its kind, status, place in the list and all else as it was), and no step or person did: ' || (to_jsonb(l2) - array['said', 'updated_at'] = to_jsonb(l) - array['said', 'updated_at']
    and l2.kind = 'buyer' and l2.status = 'open' and (select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.crm_tasks x where x.lead_id = l.id) is not distinct from steps
    and (select to_jsonb(x)::text from public.crm_contacts x where x.id = s.contact_id) = who) || E';\n';

  -- ── the suburb is the library's, or Dunedin ──
  tk := tks[2]; select * into s from public.report_signups where mobile_norm = '02999999702'; ok := true;
  for r in select * from (values ('{"own": "here", "own_in": "Rbhill"}'::jsonb, 'in Rbhill'), ('{"own": "here", "own_in": "Rbnowhere <b>"}', 'in Dunedin'), ('{"own": "here", "own_in": "Rbvale"}', 'in Rbvale'), ('{"own": "here"}', 'in Dunedin'),
      ('{"own": "elsewhere", "own_in": "Rbvale"}', 'elsewhere'), ('{"own": "here", "own_in": ["Rbvale"]}', 'in Dunedin'), ('{"own": "here", "own_in": null}', 'in Dunedin')) x(p, w) loop
    perform public.report_public_more(tk, 'rb-aq-net-2', r.p); ok := ok and (select own_home = r.w from public.report_signups where id = s.id);
  end loop;
  out := out || 'a suburb the library has is named, anything else is Dunedin, and what was typed is nowhere in the lead: ' || (ok and (select said like '%Owns a home in Dunedin.%' and said !~ 'nowhere|<b>|\[' from public.leads where id = s.lead_id)) || '; ';
  delete from public.report_cache where id = 1; perform public.report_public_more(tk, 'rb-aq-net-2', '{"own": "no"}');
  perform public.report_public_more(tk, 'rb-aq-net-2', '{"own": "here", "own_in": "Rbvale"}');
  out := out || 'with the report''s own copy missing, one they chose is still named, and the copy is not made here: ' || ((select own_home = 'in Rbvale' from public.report_signups where id = s.id) and not exists (select 1 from public.report_cache where id = 1)) || '; ';
  perform public.report_cache_fresh();
  out := out || 'a call asked for in the same breath is taken too, and the email to Tim is told nothing new: ' || (select x->>'call_new' = 'true' and x->'more'->>'own' = 'no' and not (x->'person') ? 'own_home' from public.report_public_more(tk, 'rb-aq-net-2', '{"own": "no", "call": "true"}') x) || E';\n';

  -- ── what can't be taken ──
  tk := tks[3]; select * into s from public.report_signups where mobile_norm = '02999999703'; select to_jsonb(x)::text into v from public.leads x where x.id = s.lead_id; ok := true;
  foreach j in array array['{"own": "maybe"}', '{"away": "maybe"}', '{"own": "in Rbvale"}', '{"own": "HERE"}', '{"own": "no", "away": "Yes"}', '{"own": ["no"]}', '{"own": true}']::jsonb[] loop
    begin perform public.report_public_more(tk, 'rb-aq-net-3', j); ok := false; exception when others then ok := ok and sqlerrm = 'Please choose one'; end;
  end loop;
  begin perform public.report_public_more(tk, 'rb-aq-net-3', '{"own": "here", "own_in": "Rbvale", "address": "Rbexample Street"}'); ok := false; exception when others then ok := ok and sqlerrm like 'Please add your street address, for example %'; end;
  out := out || 'an answer that isn''t one, or an address that can''t be taken beside one: said in plain words, nothing kept: ' || (ok and (select own_home is null and own_away is null and address = '' from public.report_signups where id = s.id) and (select to_jsonb(x)::text = v from public.leads x where x.id = s.lead_id)) || '; ';
  perform public.report_public_more(tk, 'rb-aq-net-3', '{"own": "", "away": null}');
  out := out || 'none given: nothing changes: ' || ((select own_home is null and own_away is null from public.report_signups where id = s.id) and (select to_jsonb(x)::text = v from public.leads x where x.id = s.lead_id)) || '; ';
  ok := true;
  foreach v in array array['yes', 'in ', 'in', '', 'in ' || repeat('a', 198)] loop
    begin update public.report_signups set own_home = v where id = s.id; ok := false; exception when check_violation then null; end;
  end loop;
  begin update public.report_signups set own_away = 'maybe' where id = s.id; ok := false; exception when check_violation then null; end;
  out := out || 'the table itself allows no other answer: ' || ok || '; ';
  out := out || 'a link that isn''t theirs: closed: ' || (public.report_public_more(repeat('A', 43), 'rb-aq-net-3', '{"own": "no"}')->>'reason' = 'closed') || '; ';
  -- (Tim has deleted their lead since: there is nowhere to keep an answer, and their page goes straight to the email)
  update public.report_signups set lead_id = null where id = s.id;
  out := out || 'their lead gone: closed, nothing kept: ' || (public.report_public_more(tk, 'rb-aq-net-3', '{"own": "no"}')->>'reason' = 'closed' and (select own_home is null from public.report_signups where id = s.id)) || E';\n';

  -- ── the address goes the way it always has ──
  tk := tks[4]; select * into s from public.report_signups where mobile_norm = '02999999704'; perform public.report_public_more(tk, 'rb-aq-net-4', '{"own": "no"}');
  j := public.report_public_more(tk, 'rb-aq-net-4', '{"own": "here", "own_in": "Rbvale", "address": "12 Rbkept Street, Rbvale"}'); select * into l from public.leads where id = s.lead_id;
  out := out || 'an answer that didn''t save the first time, sent with the address: both kept, in order: ' || (j->>'ok' = 'true' and j->'more'->>'own' = 'here' and j->'more'->>'address' = 'true' and l.said like '%: Owns a home in Rbvale. Their address: 12 Rbkept Street, Rbvale.') || '; ';
  out := out || '068''s own path: a seller lead at the new place, theirs: ' || (l.kind = 'seller' and l.status = 'open' and l.property_id is not null and exists (select 1 from public.crm_property_links x where x.contact_id = s.contact_id and x.property_id = l.property_id and x.role = 'owner' and x.source = 'lead' and x.is_current)) || '; ';
  out := out || 'no answer holds the address: ' || (j::text !~ 'Rbkept') || '; ';
  -- the page the texts open, and the report asked for, say what is answered and never what
  select x into j from public.report_signups y, public.report_texts_page(y) x where y.id = s.id; j2 := public.report_public_report(tk, 'rb-aq-net-4');
  out := out || 'the texts'' own pages are told it is answered, never the address or the suburb: ' || (j->'more' = '{"call": false, "off": false, "email": false, "own": "here", "away": null, "address": true}'::jsonb and j2->>'limited' = 'true' and j2->'more' = j->'more' and j::text !~ 'Rbkept' and j2::text !~ 'Rbkept'
    and (select array_agg(k order by k) from jsonb_object_keys(j->'more') k) = array['address', 'away', 'call', 'email', 'off', 'own']) || E';\n';

  -- ── Tim's lead page ──
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_report_signups(s.lead_id)->0; j2 := public.agent_report_signups((select lead_id from public.report_signups where mobile_norm = '02999999701'))->0;
  out := out || 'Tim''s lead page is given both, and neither when not asked: ' || (j->>'own_home' = 'in Rbvale' and j->'own_away' = 'null'::jsonb and j->>'address' = '12 Rbkept Street, Rbvale' and j2->>'own_home' = 'no' and j2->>'own_away' = 'no'
    and (select x->'own_home' = 'null'::jsonb and x->'own_away' = 'null'::jsonb from (select public.agent_report_signups((select lead_id from public.report_signups where mobile_norm = '02999999705'))->0 x) y)) || '; ';
  perform set_config('request.jwt.claims', '', true); ok := false;
  begin perform public.agent_report_signups(s.lead_id); exception when others then ok := sqlerrm = 'Agent only'; end;
  out := out || 'only Tim''s: ' || ok || '; ';
  -- a lead he has closed, or made his own: the answer is in its words, and it stays as he left it
  tk := tks[5]; select * into s from public.report_signups where mobile_norm = '02999999705'; update public.leads set status = 'closed', closed_reason = 'other', closed_at = now(), said = 'Tim wrote this.' where id = s.lead_id; select * into l from public.leads where id = s.lead_id;
  perform public.report_public_more(tk, 'rb-aq-net-5', '{"own": "elsewhere"}'); select * into l2 from public.leads where id = l.id;
  out := out || 'a lead he has closed stays closed, with the line after his own words: ' || (l2.said like 'Tim wrote this. %: Owns a home elsewhere in Dunedin.' and to_jsonb(l2) - array['said', 'updated_at'] = to_jsonb(l) - array['said', 'updated_at']) || '; ';
  
  insert into public.offer_hits (kind, net) select 'report_more', 'sig:' || s.id::text from generate_series(1, 20);
  out := out || '068''s limit of 20 an hour still holds: ' || (public.report_public_more(tk, 'rb-aq-net-5', '{"own": "no"}')->>'reason' = 'busy_network' and (select own_home = 'elsewhere' from public.report_signups where id = s.id)) || E';\n';

  -- ── quick with thousands ──
  delete from public.offer_hits where kind like 'report%'; tk := tks[1];
  if (select count(*) from public.market_sales) < 2000 then
    insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) select 'Rbtown ' || (x % 60), today - (x % 300), 500000 + x, 'other', x || ' Rbmany Street', 9, now() - interval '3 hours' from generate_series(1, 2500) x;
  end if;
  delete from public.report_cache where id = 1; perform public.report_cache_fresh();
  insert into public.report_signups (token_hash, first_name, last_name, mobile, mobile_norm, via, way_in, net_hash, last_sent_at)
    select encode(extensions.digest('rb-aq-' || x, 'sha256'), 'hex'), 'Rbtest', 'Rbthousand', '02977' || (10000 + x), '02977' || (10000 + x), 'online', 'texts_page', repeat('b', 64), now() from generate_series(1, 3000) x;
  -- a call comes on a connection of its own: without this it would reuse the plans made above for a table of a few rows
  discard plans;
  t0 := clock_timestamp(); j := public.report_public_more(tk, 'rb-aq-net-1', '{"own": "here", "own_in": "Rbhill"}');
  out := out || 'one answer among 3,000 sign-ups, with thousands of sales, under a second: ' || (j->>'ok' = 'true' and (select own_home = 'in Rbhill' from public.report_signups where mobile_norm = '02999999701') and clock_timestamp() - t0 < interval '1 second') || ' (' || round(extract(epoch from clock_timestamp() - t0)::numeric, 2) || 's);';

  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' or out is null then 'PROBLEMS: ' || coalesce((select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g'))::text, 'a check gave no answer') else 'all checks passed' end || E'\n' || coalesce(out, '');
  raise exception 'ROLLBACK %', out;
end $t$;
