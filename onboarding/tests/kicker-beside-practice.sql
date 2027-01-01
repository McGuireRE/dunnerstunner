-- Rollback test for migration 136 (the line beside the kicker). Built, and run on a local copy, by tests/kicker-beside-local.js. Invented homes, people and figures only.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; td date := (now() at time zone 'Pacific/Auckland')::date; pid uuid; pid2 uuid; aid uuid; aid2 uuid; k text;  sid uuid; sid2 uuid; ag uuid; ag2 uuid; p1 uuid; p2 uuid; px uuid; oid1 uuid; snap jsonb; ts bigint; u uuid[];
  ag3 uuid; p3 uuid; p4 uuid; two jsonb; fa jsonb; fb jsonb; at0 timestamptz; agent text; owner1 text; owner2 text; seen text; stale text; stranger text; b_agr text; b_sig text; b_ev text; b_snaps text; b_funcs text; b_trg text; b_pol text; b_views text; b_pri text;
  fee jsonb := '{"flat":"10,000","thr":"400000","aboveType":"pct","pct":"2","thr2":"600000","pct2":"1.5","min":"9000"}'; shown jsonb := '{"button":"I agree and sign","front_page":{"rb":"words"},"signing_method":"forged","config":{"flat":"1"},"tap":{"x":1},"rea_guides":[{"guide":"agency","version":"RB1","file":"a.pdf"},{"guide":"sale_purchase","version":"RB1","file":"b.pdf"}]}';
begin
  perform set_config('lock_timeout', '3s', true);   -- it changes his usual fee's row (and puts it back): never wait behind anyone for long
  ts := extract(epoch from now())::bigint;
  select array_agg(id) into u from (select id from auth.users order by id limit 2) q;
  if coalesce(cardinality(u), 0) < 2 then u := array['00000000-0000-4000-8000-0000000000e4', '00000000-0000-4000-8000-0000000000e5']::uuid[]; insert into auth.users (id, email) values (u[1], 'rb-u1@example.com'), (u[2], 'rb-u2@example.com'); end if;
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', u[1], 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1', 'amr', jsonb_build_array(jsonb_build_object('method', 'otp', 'timestamp', ts + 1)))::text;
  owner2 := jsonb_build_object('sub', u[2], 'email', 'rb-other@example.com', 'role', 'authenticated', 'aal', 'aal1', 'amr', jsonb_build_array(jsonb_build_object('method', 'otp', 'timestamp', ts + 1)))::text;
  stale := replace(owner1, (ts + 1)::text, (ts - 60)::text); stranger := replace(owner1, 'rb-owner', 'rb-stranger');
  insert into public.properties (address) values ('9 Rbhome Street, Rbvale') returning id into pid; insert into public.properties (address) values ('10 Rbhome Street, Rbvale') returning id into pid2;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner'), (pid, 2, 'Casey Rbother', 'Casey', 'rb-other@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, jsonb_build_object('v', 1, 'priorities', public.ap_pri_set(null), 'fee', fee || '{"flat":"77,777"}'),
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[]') returning id into aid;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com', 'rb-other@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim'); sid := (j->>'snapshot_id')::uuid;
  insert into public.agreements (ref, property_id, address, config, status) values ('RB-PRACTICE-136-1', pid, '9 Rbhome Street, Rbvale', '{"agent_notes":"RB private"}', 'draft') returning id into ag;
  insert into public.agreements (ref, property_id, address, config, status) values ('RB-PRACTICE-136-2', pid2, '10 Rbhome Street, Rbvale', fee, 'draft') returning id into ag2;
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag, 'Robin Rbowner', 'rb-owner@example.com', 1) returning id into p1;
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag, 'Casey Rbother', 'rb-other@example.com', 2) returning id into p2;
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag2, 'Robin Rbowner', 'rb-owner@example.com', 1) returning id into px;
  perform set_config('request.jwt.claims', '', true);
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_agr from public.agreements q; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_sig from public.signatures q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_ev from public.appraisal_events q; select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_snaps from public.appraisal_snapshots q;
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_views from public.appraisal_views q;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and true;
  select md5(pg_get_functiondef(oid)) || coalesce(proacl::text, '') into b_pri from pg_proc where oid = 'public.ap_pri_set(jsonb)'::regprocedure;
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into b_trg from pg_trigger where not tgisinternal; select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) into b_pol from pg_policies q where schemaname = 'public';

create function public.vendor_kicker_beside(p_snapshot uuid) returns text language sql stable security definer set search_path = public as $$
  select nullif(btrim(s.usual->>'pct'), '') from public.signup_live(p_snapshot, true) o join public.agreements ag on ag.id = o.agreement_id cross join public.signup_settings s
   where ag.config->>'aboveType' = 'split' or exists (select 1 from jsonb_array_elements(coalesce(o.offers, '[]'::jsonb)) v where v->>'aboveType' = 'split')
   limit 1 $$;
revoke all on function public.vendor_kicker_beside(uuid) from public, anon, authenticated;
grant execute on function public.vendor_kicker_beside(uuid) to authenticated;

  if coalesce(( b_agr = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.agreements q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no agreement changed'); end if;
  if coalesce(( b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'vendor_kicker_beside')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no function that was there changed'); end if;
  if coalesce(( b_trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal) and b_pol = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) from pg_policies q where schemaname = 'public')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no trigger and no rule changed'); end if;
  if coalesce(( not has_function_privilege('anon', 'public.vendor_kicker_beside(uuid)', 'execute') and has_function_privilege('authenticated', 'public.vendor_kicker_beside(uuid)', 'execute')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('only someone signed in can call it'); end if;

  update public.signup_settings set usual = '{"aboveType":"whole","pct":"3.3","min":"7777"}', kicker = '{"low":"1","high":"10","from":"80"}' where id;
  fb := '{"aboveType":"split","pct":"1","thr":"400,000","pct2":"9"}'; two := jsonb_build_object('offers', jsonb_build_array('{"aboveType":"none","flat":"18,000"}'::jsonb, fb));
  -- a kicker alone, open for one owner
  perform set_config('request.jwt.claims', agent, true); update public.agreements set config = public.fee_put(config, fb) where id = ag; perform public.agent_signup_open(sid, ag, p1, 'distance', fb);
  perform set_config('request.jwt.claims', owner1, true); if coalesce(( public.vendor_kicker_beside(sid) = '3.3'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner it is open for, a kicker: the one figure, and nothing else'); end if;
  perform set_config('request.jwt.claims', stale, true); if coalesce(( public.vendor_kicker_beside(sid) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('before their code: nothing'); end if;
  perform set_config('request.jwt.claims', owner2, true); if coalesce(( public.vendor_kicker_beside(sid) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the other owner, not open: nothing'); end if;
  perform set_config('request.jwt.claims', stranger, true); if coalesce(( public.vendor_kicker_beside(sid) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone holding the link: nothing'); end if;
  perform set_config('request.jwt.claims', '', true); if coalesce(( public.vendor_kicker_beside(sid) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody signed in: nothing'); end if;
  perform set_config('request.jwt.claims', owner1, true); if coalesce(( public.vendor_kicker_beside(gen_random_uuid()) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another appraisal: nothing'); end if;
  -- a fee that isn't a kicker
  perform set_config('request.jwt.claims', agent, true); update public.agreements set config = public.fee_put(config, '{"aboveType":"whole","pct":"2"}') where id = ag; perform public.agent_signup_open(sid, ag, p1, 'distance', '{"aboveType":"whole","pct":"2"}');
  perform set_config('request.jwt.claims', owner1, true); if coalesce(( public.vendor_signup_read(sid)->'fee'->>'pct' = '2' and public.vendor_kicker_beside(sid) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no kicker on the page: nothing'); end if;
  -- one of the fees to choose from
  perform set_config('request.jwt.claims', agent, true); perform public.agent_fee_set(ag, (select updated_at from public.agreements where id = ag), two); perform public.agent_signup_open(sid, ag, p1, 'distance', two);
  perform set_config('request.jwt.claims', owner1, true); if coalesce(( public.vendor_kicker_beside(sid) = '3.3'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a kicker among the fees to choose from'); end if;
  update public.signup_settings set usual = '{"aboveType":"whole","pct":" "}' where id; if coalesce(( public.vendor_kicker_beside(sid) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no usual percentage saved: nothing'); end if;
  update public.signup_settings set usual = '{"pct":"3.3"}' where id; update public.signup_opens set opened_at = now() - interval '2 hours', ends_at = now() - interval '1 hour' where agreement_id = ag and ended_at is null; if coalesce(( public.vendor_kicker_beside(sid) is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('after the hour: nothing'); end if;

  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
