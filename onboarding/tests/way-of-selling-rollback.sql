-- Rollback test for migration 120 (the way of selling). tests/way-of-selling-rollback.js puts the whole migration inside the block, so one statement applies
-- it, runs the checks and then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented homes, people and figures only; no email.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; td date := (now() at time zone 'Pacific/Auckland')::date; pid uuid; aid uuid; chain uuid; sid uuid; sid0 uuid; ag uuid; p1 uuid; p2 uuid; k text; n int; at0 timestamptz; u uuid[]; tl uuid;
  agent text; owner1 text; owner2 text; stranger text; b_agr text; b_sig text; b_ev text; b_snaps text; b_views text; b_funcs text; b_trg text; b_pol text; b_tab text; copy0 text;
begin
  select array_agg(id) into u from (select id from auth.users order by id limit 2) q;
  if coalesce(cardinality(u), 0) < 2 then u := array['00000000-0000-4000-8000-0000000000e4', '00000000-0000-4000-8000-0000000000e5']::uuid[]; insert into auth.users (id, email) values (u[1], 'rb-u1@example.com'), (u[2], 'rb-u2@example.com'); end if;
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', u[1], 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text; owner2 := jsonb_build_object('sub', u[2], 'email', 'rb-other@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  stranger := replace(owner1, 'rb-owner', 'rb-stranger');
  insert into public.properties (address) values ('9 Rbway Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner'), (pid, 2, 'Casey Rbother', 'Casey', 'rb-other@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB', '9 Rbway Street, Rbvale', 'Robin', 'draft', td, jsonb_build_object('v', 1, 'method', 'deadline', 'priorities', public.ap_pri_set(null)),
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}],"method":{"key":"deadline","name":"Deadline sale","text":""}}', '[]') returning id into aid;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com', 'rb-other@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim'); sid0 := (j->>'snapshot_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_agr from public.agreements q; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_sig from public.signatures q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_ev from public.appraisal_events q; select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_snaps from public.appraisal_snapshots q;
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_views from public.appraisal_views q;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('appraisal_snapshot_build', 'vendor_appraisal_proceed');
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into b_trg from pg_trigger where not tgisinternal; select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) into b_pol from pg_policies q where schemaname = 'public';
  select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) into b_tab from information_schema.columns c where c.table_schema = 'public';

__MIGRATION__

  -- ── what it leaves alone ──
  CHECK('no agreement changed', b_agr is not distinct from (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.agreements q));
  CHECK('no signature changed', b_sig = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q));
  CHECK('no event changed', b_ev = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_events q));
  CHECK('no sent copy changed', b_snaps = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.appraisal_snapshots q));
  CHECK('no appraisal changed', b_views = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.appraisal_views q));
  CHECK('no other function changed', b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('appraisal_snapshot_build', 'vendor_appraisal_proceed', 'ap_way_words', 'vendor_method_state', 'vendor_method_choose', 'agent_method_use')));
  CHECK('no trigger changed', b_trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal));
  CHECK('no policy changed', b_pol = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) from pg_policies q where schemaname = 'public'));
  CHECK('no table and no column added', b_tab = (select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) from information_schema.columns c where c.table_schema = 'public'));
  CHECK('nobody signed out can call any of it', not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('ap_way_words', 'vendor_method_state', 'vendor_method_choose', 'agent_method_use') and has_function_privilege('anon', p.oid, 'execute')));
  CHECK('the words are for the database only', not has_function_privilege('authenticated', 'public.ap_way_words(text)', 'execute'));
  foreach k in array array['sent', 'opened', 'proceeded', 'plan_built', 'update_asked', 'expiry_done', 'shared', 'share_stopped', 'change_asked', 'withdrawn', 'answer_changed', 'fee_asked', 'fee_offered', 'method_chosen', 'method_used'] loop
    CHECK('the kind is still allowed: ' || k, (select pg_get_constraintdef(oid) like '%''' || k || '''%' from pg_constraint where conname = 'appraisal_events_kind_check')); end loop;

  -- ── the words ──
  CHECK('the agreement''s own words for each', (select string_agg(public.ap_way_words(x), '|' order by o) from unnest(array['deadline', 'auction', 'tender', 'eoi', 'over', 'from', 'ask', 'negotiation']) with ordinality q(x, o)) =
    'Deadline sale|Auction|Tender|Expressions of interest|Price by negotiation|Price by negotiation|Price by negotiation|Price by negotiation');
  CHECK('anything else is not one', public.ap_way_words('open') is null and public.ap_way_words('') is null and public.ap_way_words(null) is null and public.ap_way_words('Deadline') is null);

  -- ── a copy sent before this one stays as it was ──
  perform set_config('request.jwt.claims', owner1, true);
  REFUSED('picked on a copy sealed before look 18', format('select public.vendor_method_choose(%L, %L)', sid0, 'tender'), 'Not found');

  -- ── sent now ──
  perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address) values ('10 Rbway Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner'), (pid, 2, 'Casey Rbother', 'Casey', 'rb-other@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) select pid, title, '10 Rbway Street, Rbvale', prepared_for, 'draft', prepared_on, setup, fields, sections from public.appraisal_views where id = aid returning id into aid;
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com', 'rb-other@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim'); sid := (j->>'snapshot_id')::uuid; select chain_id, md5(content::text) into chain, copy0 from public.appraisal_snapshots where id = sid; CHECK('a copy sent now is look 18', (select (content->>'look')::int = 18 from public.appraisal_snapshots where id = sid));
  insert into public.agreements (ref, property_id, address, config, status) values ('RB-PRACTICE-120-1', pid, '10 Rbway Street, Rbvale', '{"method":"Deadline sale","agent_notes":"RB private"}', 'draft') returning id into ag;
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag, 'Robin Rbowner', 'rb-owner@example.com', 1) returning id into p1; insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag, 'Casey Rbother', 'rb-other@example.com', 2) returning id into p2;

  -- ── who may ──
  perform set_config('request.jwt.claims', stranger, true); REFUSED('a stranger reads', format('select public.vendor_method_state(%L)', sid), 'Not found'); REFUSED('a stranger picks', format('select public.vendor_method_choose(%L, %L)', sid, 'tender'), 'Not found');
  perform set_config('request.jwt.claims', '', true); REFUSED('nobody signed in reads', format('select public.vendor_method_state(%L)', sid), 'Not found'); REFUSED('nobody signed in picks', format('select public.vendor_method_choose(%L, %L)', sid, 'tender'), 'Not found');
  perform set_config('request.jwt.claims', owner1, true); REFUSED('a seller uses Tim''s button', format('select public.agent_method_use(%L, %L)', sid, 'tender'), 'Agent only');
  REFUSED('one that isn''t there', format('select public.vendor_method_choose(%L, %L)', sid, 'open'), 'couldn''t be read'); REFUSED('nothing at all', format('select public.vendor_method_choose(%L, null)', sid), 'couldn''t be read');
  REFUSED('a copy that isn''t there', format('select public.vendor_method_choose(%L, %L)', gen_random_uuid(), 'tender'), 'Not found');

  -- ── picking ──
  begin j := public.vendor_appraisal_proceed(sid); CHECK('proceeding with none used carries the sealed one', (select appraisal->>'method' = 'Deadline sale' from public.prelistings where id = (j->>'prelisting_id')::uuid)); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nPROCEED SEALED: ' || sqlerrm; end if; end;
  j := public.vendor_method_state(sid); CHECK('nothing picked yet: as the copy says', j->'method' = 'null'::jsonb and j->'closed' = 'false'::jsonb);
  j := public.vendor_method_choose(sid, 'tender'); CHECK('picked', j = '{"ok":true,"method":"tender"}'); CHECK('and there next time', public.vendor_method_state(sid)->>'method' = 'tender');
  CHECK('kept as theirs, for Tim to see', (select count(*) = 1 and bool_and(actor = 'rb-owner@example.com' and detail = '{"method":"tender"}' and seen_at is null and chain_id = chain and property_id = pid) from public.appraisal_events where snapshot_id = sid and kind = 'method_chosen'));
  perform public.vendor_method_choose(sid, 'tender'); CHECK('the same one again keeps nothing new', (select count(*) = 1 from public.appraisal_events where snapshot_id = sid and kind = 'method_chosen'));
  CHECK('only a preference: the agreement, the appraisal and the copy stay', (select config->>'method' = 'Deadline sale' from public.agreements where id = ag) and (select setup->>'method' = 'deadline' from public.appraisal_views where id = aid) and (select md5(content::text) = copy0 from public.appraisal_snapshots where id = sid));
  perform set_config('request.jwt.claims', owner2, true); CHECK('the other owner is not told what the first picked', public.vendor_method_state(sid)->'method' = 'null'::jsonb); perform public.vendor_method_choose(sid, 'auction');
  perform set_config('request.jwt.claims', owner1, true); CHECK('and each keeps their own', public.vendor_method_state(sid)->>'method' = 'tender');

  -- ── "Use this" ──
  perform set_config('request.jwt.claims', agent, true); REFUSED('used: not one of them', format('select public.agent_method_use(%L, %L)', sid, 'open'), 'isn''t one of the ways');
  j := public.agent_method_use(sid, 'over'); CHECK('used: the draft takes the agreement''s own words', j->>'agreement' = 'used' and j->>'words' = 'Price by negotiation' and j->'campaign' = 'false'::jsonb and (select config = '{"method":"Price by negotiation","agent_notes":"RB private"}' from public.agreements where id = ag));
  CHECK('and what they picked is marked as seen', not exists (select 1 from public.appraisal_events where chain_id = chain and kind = 'method_chosen' and seen_at is null)); CHECK('his own is never new to him', (select seen_at is not null and notified_at is not null and actor = 'rb-agent@example.com' from public.appraisal_events where id = (j->>'event_id')::bigint));
  CHECK('the sent copy never changes', (select md5(content::text) = copy0 from public.appraisal_snapshots where id = sid));
  perform set_config('request.jwt.claims', owner1, true); CHECK('both sellers now see the one he used', public.vendor_method_state(sid)->>'method' = 'over'); perform set_config('request.jwt.claims', owner2, true); CHECK('the other too', public.vendor_method_state(sid)->>'method' = 'over');
  perform public.vendor_method_choose(sid, 'auction'); CHECK('and may pick another after', public.vendor_method_state(sid)->>'method' = 'auction' and (select count(*) = 1 from public.appraisal_events where chain_id = chain and kind = 'method_chosen' and seen_at is null));
  perform set_config('request.jwt.claims', agent, true); select updated_at into at0 from public.agreements where id = ag; j := public.agent_method_use(sid, 'from'); CHECK('the same words again leave the draft untouched', j->>'agreement' = 'used' and (select updated_at = at0 from public.agreements where id = ag));
  -- a date set for the old way goes with it, and only then
  begin update public.agreements set config = config || '{"method":"Auction","methodDate":"RB Thursday, 4pm"}' where id = ag; j := public.agent_method_use(sid, 'auction'); CHECK('the same way keeps its date', j->>'undated' = '' and (select config->>'methodDate' = 'RB Thursday, 4pm' from public.agreements where id = ag));
    j := public.agent_method_use(sid, 'tender'); CHECK('another way: the old date goes, and he is told', (select detail = '{"method":"tender","undated":"RB Thursday, 4pm"}' from public.appraisal_events where id = (j->>'event_id')::bigint) and j->>'undated' = 'RB Thursday, 4pm' and (select config = '{"method":"Tender","agent_notes":"RB private"}' from public.agreements where id = ag)); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nTHE DATE: ' || sqlerrm; end if; end;
  -- "I'd like to proceed"
  begin perform public.agent_method_use(sid, 'tender'); perform set_config('request.jwt.claims', owner1, true); j := public.vendor_appraisal_proceed(sid); CHECK('proceeding carries the way Tim used', (select appraisal->>'method' = 'Tender' and appraisal->>'price' = '$520,000 to $575,000' from public.prelistings where id = (j->>'prelisting_id')::uuid)); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nPROCEED: ' || sqlerrm; end if; end;
  -- the fees offered on it (119) aren't disturbed
  begin insert into public.signup_offers (agreement_id, offers, set_by) values (ag, '[{"aboveType":"whole","pct":"1"},{"aboveType":"none","flat":"1,000"}]', 'rb'); perform public.agent_method_use(sid, 'auction');
    CHECK('the fees they are choosing between stay', (select jsonb_array_length(offers) = 2 from public.signup_offers where agreement_id = ag) and (select config->>'method' = 'Auction' from public.agreements where id = ag)); raise exception 'back'; exception when others then if sqlerrm <> 'back' then raise; end if; end;
  -- the home's calendar with a sale method of its own
  begin select id into tl from public.property_timelines where property_id = pid and closed_at is null; insert into public.timeline_methods (timeline_id, position, method, starts_on) values (tl, 1, 'deadline', td); j := public.agent_method_use(sid, 'tender'); CHECK('told when the campaign has its own', j->'campaign' = 'true'::jsonb);
    update public.timeline_methods set ended_on = td, ended_how = 'changed' where timeline_id = tl; CHECK('and not once that has ended', public.agent_method_use(sid, 'tender')->'campaign' = 'false'::jsonb); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nTHE CALENDAR: ' || sqlerrm; end if; end;

  -- ── someone has agreed, or it has gone to be signed ──
  begin update public.agreement_people set signed_at = now() where id = p1; j := public.agent_method_use(sid, 'auction'); CHECK('one has agreed: the agreement is held as it was', j->>'agreement' = 'held' and (select config->>'method' = 'Price by negotiation' from public.agreements where id = ag)); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nHELD: ' || sqlerrm; end if; end;
  begin update public.agreements set status = 'sent' where id = ag; select count(*) into n from public.appraisal_events where chain_id = chain;
    perform set_config('request.jwt.claims', owner1, true); CHECK('gone to be signed: a seller''s tap is refused kindly', public.vendor_method_choose(sid, 'tender') = '{"ok":false,"closed":true}' and public.vendor_method_state(sid)->'closed' = 'true'::jsonb and (select count(*) = n from public.appraisal_events where chain_id = chain));
    perform set_config('request.jwt.claims', agent, true); CHECK('and his leaves the agreement alone', public.agent_method_use(sid, 'tender')->>'agreement' = 'out' and (select config->>'method' = 'Price by negotiation' from public.agreements where id = ag)); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nOUT: ' || sqlerrm; end if; end;
  begin delete from public.agreement_people where agreement_id = ag; delete from public.agreements where id = ag; CHECK('no agreement yet', public.agent_method_use(sid, 'tender')->>'agreement' = 'none'); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nNONE: ' || sqlerrm; end if; end;

  -- ── too many in a day ──
  begin perform set_config('request.jwt.claims', owner1, true); for n in 1..40 loop perform public.vendor_method_choose(sid, case when n % 2 = 0 then 'tender' else 'auction' end); end loop; bad := bad || E'\nFORTY CHANGES IN A DAY WERE ALLOWED'; exception when others then if position('a lot today' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\nTOO MANY: ' || sqlerrm; end if; end;

  -- ── withdrawn, an earlier sale, a newer version ──
  begin perform set_config('request.jwt.claims', agent, true); update public.properties set cycle_at = now() + interval '1 minute' where id = pid; REFUSED('used for an earlier sale of the home', format('select public.agent_method_use(%L, %L)', sid, 'tender'), 'earlier sale'); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nEARLIER: ' || sqlerrm; end if; end;
  begin perform set_config('request.jwt.claims', agent, true); perform public.agent_appraisal_withdraw(chain, 1, 'market', 'RB something has changed.'); REFUSED('used after it was withdrawn', format('select public.agent_method_use(%L, %L)', sid, 'tender'), 'withdrawn');
    perform set_config('request.jwt.claims', owner1, true); REFUSED('picked after it was withdrawn', format('select public.vendor_method_choose(%L, %L)', sid, 'tender'), 'Not found'); REFUSED('read after it was withdrawn', format('select public.vendor_method_state(%L)', sid), 'Not found'); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nWITHDRAWN: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', owner1, true); perform public.vendor_method_choose(sid, 'eoi'); perform set_config('request.jwt.claims', agent, true); j := public.agent_appraisal_new_version(aid); aid := (j->>'appraisal_id')::uuid;
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com', 'rb-other@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal has been updated.\n\n[the appraisal link]\n\nTim'); sid0 := sid; sid := (j->>'snapshot_id')::uuid;
  REFUSED('used on the older version', format('select public.agent_method_use(%L, %L)', sid0, 'tender'), 'newer version');
  perform set_config('request.jwt.claims', owner1, true); REFUSED('picked on the older version', format('select public.vendor_method_choose(%L, %L)', sid0, 'tender'), 'Not found'); CHECK('a seller''s pick comes with them to the new version', public.vendor_method_state(sid)->>'method' = 'eoi');
  perform set_config('request.jwt.claims', owner2, true); CHECK('picked before Tim used one: the new version speaks for itself', public.vendor_method_state(sid)->'method' = 'null'::jsonb);

  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
