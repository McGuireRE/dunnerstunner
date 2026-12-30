-- Rollback test for migration 122 (the quick listing). tests/quick-listing-rollback.js puts the whole migration inside the block, so one statement applies
-- it, runs the checks and then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented homes, people and figures only; no email.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; j2 jsonb; td date := (now() at time zone 'Pacific/Auckland')::date; pid uuid; aid uuid; ag uuid; sid uuid; sale uuid; k uuid; n int; n0 int; cfg jsonb; ans jsonb; k0 text;
  agent text; owner1 text; b_agr text; b_sig text; b_snaps text; b_views text; b_funcs text; b_trg text; b_pol text; b_tab text; b_people text; b_acl text; u2 uuid := gen_random_uuid(); p1 uuid; p2 uuid; kk uuid := gen_random_uuid(); had jsonb;
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e7', 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  select usual into had from public.signup_settings limit 1;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_agr from public.agreements q; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_sig from public.signatures q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_people from public.agreement_people q; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_snaps from public.appraisal_snapshots q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_views from public.appraisal_views q;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('appraisal_snapshot_build', 'vendor_set_legal', 'vendor_send_to_lawyer', 'vendor_upsert_person');
  select string_agg(p.oid::text || p.proowner::text || p.prosecdef::text || coalesce(p.proconfig::text, '') || coalesce(p.proacl::text, ''), ',' order by p.oid) into b_acl from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('vendor_set_legal', 'vendor_send_to_lawyer', 'vendor_upsert_person');
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into b_trg from pg_trigger where not tgisinternal; select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) into b_pol from pg_policies q where schemaname = 'public';
  select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) into b_tab from information_schema.columns c where c.table_schema = 'public';

__MIGRATION__

  -- ── what it leaves alone ──
  CHECK('no agreement changed', b_agr = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.agreements q));
  CHECK('no person on an agreement changed', b_people = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.agreement_people q));
  CHECK('no signature changed', b_sig = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q));
  CHECK('no sent copy changed', b_snaps = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_snapshots q));
  CHECK('no appraisal changed', b_views = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_views q));
  CHECK('no other function changed', b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('appraisal_snapshot_build', 'vendor_set_legal', 'vendor_send_to_lawyer', 'vendor_upsert_person', 'agent_quick_list', 'appraisal_basic_ready')));
  CHECK('the owners'' own functions run for the same people, the same way', b_acl = (select string_agg(p.oid::text || p.proowner::text || p.prosecdef::text || coalesce(p.proconfig::text, '') || coalesce(p.proacl::text, ''), ',' order by p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('vendor_set_legal', 'vendor_send_to_lawyer', 'vendor_upsert_person')));
  CHECK('no other trigger changed, the ones on signed records among them', b_trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal and tgname <> 'appraisal_views_basic'));
  CHECK('no policy changed', b_pol = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) from pg_policies q where schemaname = 'public'));
  CHECK('no table and no column added', b_tab = (select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) from information_schema.columns c where c.table_schema = 'public'));
  CHECK('nobody signed out can call it', not has_function_privilege('anon', 'public.agent_quick_list(uuid,uuid,text,boolean,jsonb)', 'execute') and has_function_privilege('authenticated', 'public.agent_quick_list(uuid,uuid,text,boolean,jsonb)', 'execute'));
  CHECK('it runs as its owner, with its path set', (select prosecdef and proconfig = array['search_path=public'] from pg_proc where proname = 'agent_quick_list'));

  -- ── who, and what is refused before anything is made ──
  perform set_config('request.jwt.claims', owner1, true); select count(*) into n0 from public.properties;
  REFUSED('a seller', format('select public.agent_quick_list(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbquick Street, Rbvale', '[{"legal_name":"Robin Rbowner"}]'), 'Agent only');
  perform set_config('request.jwt.claims', agent, true);
  REFUSED('no key', 'select public.agent_quick_list(null, null, ''1 Rbquick Street, Rbvale'', false, ''[{"legal_name":"Robin Rbowner"}]'')', 'couldn''t be read');
  REFUSED('nobody', format('select public.agent_quick_list(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbquick Street, Rbvale', '[]'), 'full legal name');
  REFUSED('people that aren''t a list', format('select public.agent_quick_list(%L, null, %L, false, null)', gen_random_uuid(), '1 Rbquick Street, Rbvale'), 'full legal name');
  REFUSED('an email with no name', format('select public.agent_quick_list(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbquick Street, Rbvale', '[{"legal_name":"","email":"rb-x@example.com"}]'), 'full legal name for rb-x');
  REFUSED('half an email', format('select public.agent_quick_list(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbquick Street, Rbvale', '[{"legal_name":"Robin Rbowner","email":"robin@"}]'), 'Check the email');
  REFUSED('one person twice', format('select public.agent_quick_list(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbquick Street, Rbvale', '[{"legal_name":"Robin Rbowner"},{"legal_name":" robin  RBOWNER "}]'), 'twice');
  REFUSED('one email for two', format('select public.agent_quick_list(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbquick Street, Rbvale', '[{"legal_name":"Robin Rbowner","email":"rb-owner@example.com"},{"legal_name":"Casey Rbother","email":"RB-owner@example.com"}]'), 'share an email');
  REFUSED('no address', format('select public.agent_quick_list(%L, null, %L, false, %L)', gen_random_uuid(), ' ', '[{"legal_name":"Robin Rbowner"}]'), 'Add the address');
  REFUSED('a home that isn''t there', format('select public.agent_quick_list(%L, %L, null, false, %L)', gen_random_uuid(), gen_random_uuid(), '[{"legal_name":"Robin Rbowner"}]'), 'isn''t on file');
  CHECK('nothing was made', n0 = (select count(*) from public.properties));

  -- ── a new home, with his usual fee ──
  insert into public.signup_settings (id, usual) values (true, '{"aboveType":"whole","pct":"9.9","min":"1111"}') on conflict (id) do update set usual = excluded.usual;
  j := public.agent_quick_list(kk, null, '  1  Rbquick Street, Rbvale ', false, '[{"legal_name":"Robin Rbowner","email":"RB-Owner@example.com"},{"legal_name":"Casey Rbother"},{"legal_name":"","email":""}]');
  pid := (j->>'property_id')::uuid; ag := (j->>'agreement_id')::uuid; aid := (j->>'appraisal_id')::uuid; select config, answers into cfg, ans from public.agreements where id = ag;
  CHECK('the home, tidied', (select address = '1 Rbquick Street, Rbvale' and not profile_only from public.properties where id = pid));
  CHECK('its agreement is a draft on it', (select property_id = pid and status = 'draft' and address = '1 Rbquick Street, Rbvale' and sent_at is null and signed_at is null from public.agreements where id = ag));
  CHECK('how it starts', cfg @> jsonb_build_object('appr', 'pending', 'mktMode', 'later', 'aml', 'Manual', 'approach', 'invited', 'aboveType', 'whole', 'pct', '9.9', 'min', '1111', 'quick', jsonb_build_object('v', 1, 'appraisal', aid)));
  CHECK('nothing that only the sellers can say', not (ans ?| array['work', 'wt', 'meth', 'def', 'titleOk', 'guide', 'acks']) and coalesce((select legal->>'choice' from public.agreements where id = ag), '') = '' and not (cfg ?| array['ask', 'apprUrl', 'apprHow']));
  CHECK('its people, in order, none signed', (select string_agg(position || legal_name || email || (signed_at is null), '|' order by position) from public.agreement_people where agreement_id = ag) = '1Robin Rbownerrb-owner@example.comtrue|2Casey Rbothertrue');
  CHECK('they are owners on the home', (select string_agg(legal_name || role || email, '|' order by position) from public.property_people where property_id = pid) = 'Robin Rbownerownerrb-owner@example.com|Casey Rbotherowner');
  CHECK('its appraisal is a basic draft on the home', (select property_id = pid and status = 'draft' and setup->'basic' = 'true'::jsonb and setup ? 'v' and not (setup ? 'inspected') and fields = '{}'::jsonb and sections = '[]'::jsonb from public.appraisal_views where id = aid));
  CHECK('no appraisal was sent before', j->'appraisal_sent' = 'null'::jsonb);
  CHECK('one line in its history', (select string_agg(kind || (detail->>'via'), ',') from public.agreement_events where agreement_id = ag) = 'createdquick listing');
  CHECK('the same key gives the same answer', public.agent_quick_list(kk, null, '1 Rbquick Street, Rbvale', false, '[{"legal_name":"Robin Rbowner"}]') = j);
  CHECK('and makes nothing', (select count(*) from public.agreements where property_id = pid) = 1 and (select count(*) from public.appraisal_views where property_id = pid) = 1 and (select count(*) from public.agreement_people where agreement_id = ag) = 2);
  REFUSED('the address again, typed', format('select public.agent_quick_list(%L, null, %L, false, %L)', gen_random_uuid(), '1 rbquick street, rbvale', '[{"legal_name":"Robin Rbowner"}]'), 'already on file');
  REFUSED('the address another way', format('select public.agent_quick_list(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbquick St, Rbvale', '[{"legal_name":"Robin Rbowner"}]'), 'It''s a different property');
  j2 := public.agent_quick_list(gen_random_uuid(), null, '1 Rbquick St, Rbvale', true, '[{"legal_name":"Pat Rbthird"}]');
  CHECK('a different property, and it says so', j2->>'property_id' <> pid::text and (select count(*) from public.property_events where property_id = (j2->>'property_id')::uuid and kind = 'filed_as_different') = 1);

  -- ── the home again, with its draft: used as it is ──
  update public.agreements set config = config || '{"pct":"8.8","ask":"640000"}', answers = answers || '{"work":"no"}' where id = ag;
  j2 := public.agent_quick_list(gen_random_uuid(), pid, null, false, '[{"legal_name":"robin rbowner","email":"rb-owner@example.com"},{"legal_name":"Casey Rbother","email":"rb-other@example.com"},{"legal_name":"Alex Rbfourth"}]');
  CHECK('the same agreement and appraisal', j2->>'agreement_id' = ag::text and j2->>'appraisal_id' = aid::text and (select count(*) from public.agreements where property_id = pid) = 1);
  CHECK('what he typed is still there', (select config @> '{"pct":"8.8","ask":"640000"}' and answers @> '{"work":"no"}' from public.agreements where id = ag));
  CHECK('nobody twice, an empty email filled, the new one last', (select string_agg(position || legal_name || email, '|' order by position) from public.agreement_people where agreement_id = ag) = '1Robin Rbownerrb-owner@example.com|2Casey Rbotherrb-other@example.com|3Alex Rbfourth');
  REFUSED('a different email for someone there', format('select public.agent_quick_list(%L, %L, null, false, %L)', gen_random_uuid(), pid, '[{"legal_name":"Robin Rbowner","email":"rb-new@example.com"}]'), 'different email for Robin');

  select count(*) into n from public.agreement_people where agreement_id = ag;
  REFUSED('another name with an email somebody there has', format('select public.agent_quick_list(%L, %L, null, false, %L)', gen_random_uuid(), pid, '[{"legal_name":"Robin Rbowner"},{"legal_name":"Jo Rbnew"},{"legal_name":"Sam Rbdifferent","email":"RB-Other@example.com"}]'), 'Casey Rbother is already on this agreement with that email. Check the owners');
  begin perform public.agent_quick_list(gen_random_uuid(), pid, null, false, '[{"legal_name":"Sam Rbdifferent","email":"rb-other@example.com"}]'); exception when others then get stacked diagnostics k0 = pg_exception_detail; CHECK('and it says which agreement, to open', k0 = 'agreement ' || ag::text); end;
  CHECK('nobody added, nobody changed', n = (select count(*) from public.agreement_people where agreement_id = ag) and (select legal_name = 'Casey Rbother' from public.agreement_people where agreement_id = ag and email = 'rb-other@example.com'));
  begin update public.agreement_people set email = '' where agreement_id = ag and legal_name = 'Robin Rbowner';
    REFUSED('somebody with no email yet, given another owner''s', format('select public.agent_quick_list(%L, %L, null, false, %L)', gen_random_uuid(), pid, '[{"legal_name":"Robin Rbowner","email":"rb-other@example.com"}]'), 'Casey Rbother is already on this agreement with that email. Check the owners');
    CHECK('and the home''s own file still names them both', (select count(distinct legal_name) from public.property_people where property_id = pid and legal_name in ('Robin Rbowner', 'Casey Rbother')) = 2); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nNO EMAIL: ' || sqlerrm; end if; end;
  begin update public.agreement_people set legal_name = '' where agreement_id = ag and email = 'rb-other@example.com';
    REFUSED('the same when that person has no name yet', format('select public.agent_quick_list(%L, %L, null, false, %L)', gen_random_uuid(), pid, '[{"legal_name":"Sam Rbdifferent","email":"rb-other@example.com"}]'), 'Someone with no name yet is already on this agreement with that email'); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nNO NAME: ' || sqlerrm; end if; end;

  -- ── no usual fee in his settings ──
  update public.signup_settings set usual = '{"aboveType":"whole","min":"1111"}' where id; j2 := public.agent_quick_list(gen_random_uuid(), null, '2 Rbquick Street, Rbvale', false, '[{"legal_name":"Robin Rbowner"}]');
  CHECK('no fee is made up', (select not (config ?| array['pct', 'min', 'flat', 'aboveType']) from public.agreements where id = (j2->>'agreement_id')::uuid));

  -- ── a home on a lead, with things on its file ──
  perform set_config('app.lead_make', 'on', true); insert into public.properties (address, profile_only, title_ref, description, disclosures, ownership) values ('3 Rbquick Street, Rbvale', true, 'RB1/1', '{"pBed":"3","chattels":["Stove"]}', '{"work":"no","wt":"no","meth":"no","def":"no","hazards":["Dog"]}', '{"capacity":"Trustee","entity":"Rb Trust","titleOk":true}') returning id into k; perform set_config('app.lead_make', '', true);
  j2 := public.agent_quick_list(gen_random_uuid(), k, 'words that aren''t read', false, '[{"legal_name":"Robin Rbowner"}]');
  CHECK('the lead''s home becomes the file', j2->>'property_id' = k::text and not (select profile_only from public.properties where id = k) and (select address from public.agreements where id = (j2->>'agreement_id')::uuid) = '3 Rbquick Street, Rbvale');
  CHECK('its file''s facts come with it, what was disclosed doesn''t', (select answers = '{"pBed":"3","chattels":["Stove"],"hazards":["Dog"],"capacity":"Trustee","entity":"Rb Trust"}'::jsonb and config->>'title' = 'RB1/1' from public.agreements where id = (j2->>'agreement_id')::uuid));

  -- ── giving the basic appraisal ──
  foreach k0 in array array['none', 'phone'] loop update public.appraisal_views set setup = setup || jsonb_build_object('inspected', k0), fields = '{"ranges":[{"key":"A","option":"Your home","low":600000,"high":660000}]}', sections = '[{"type":"para","text":"Hello"},{"type":"opinion"}]' where id = aid;
    REFUSED('given without saying how he saw it: ' || k0, format('select public.agent_appraisal_send(%L, %L, %L, %L)', aid, array['rb-owner@example.com'], 'Your appraisal: RB', 'Hello [the appraisal link]'), 'how you inspected'); end loop;
  update public.appraisal_views set setup = setup || '{"inspected":"video"}' where id = aid;
  REFUSED('said in the set-up and not in the appraisal', format('select public.agent_appraisal_send(%L, %L, %L, %L)', aid, array['rb-owner@example.com'], 'Your appraisal: RB', 'Hello [the appraisal link]'), 'doesn''t say how you inspected');
  update public.appraisal_views set sections = '[{"type":"para","text":"Hello"},{"type":"para","text":"Inspected by video link."},{"type":"opinion"}]' where id = aid;
  REFUSED('no sale and no reason', format('select public.agent_appraisal_send(%L, %L, %L, %L)', aid, array['rb-owner@example.com'], 'Your appraisal: RB', 'Hello [the appraisal link]'), 'no comparable sales');
  update public.appraisal_views set setup = setup || '{"noSales":"Nothing like it has sold in RB for two years."}' where id = aid;
  REFUSED('a reason that isn''t in the appraisal', format('select public.agent_appraisal_send(%L, %L, %L, %L)', aid, array['rb-owner@example.com'], 'Your appraisal: RB', 'Hello [the appraisal link]'), 'doesn''t say why');
  begin update public.appraisal_views set sections = sections || '[{"type":"para","text":"Nothing like it has sold in RB for two years."}]' where id = aid;
    CHECK('a reason, said: it goes', (public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'Your appraisal: RB', 'Hello [the appraisal link]')->>'version') = '1'); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nREASON: ' || sqlerrm; end if; end;
  insert into public.appraisal_comps (appraisal_id, position, status, address, price, shown) values (aid, 1, 'listed', '7 Rbquick Street', 610000, true), (aid, 2, 'sold', '8 Rbquick Street', 620000, false); update public.appraisal_views set setup = setup - 'noSales' where id = aid;
  REFUSED('one for sale, and one sold but not shown', format('select public.agent_appraisal_send(%L, %L, %L, %L)', aid, array['rb-owner@example.com'], 'Your appraisal: RB', 'Hello [the appraisal link]'), 'no comparable sales');
  update public.appraisal_comps set shown = true where appraisal_id = aid; j2 := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'Your appraisal: RB', 'Hello [the appraisal link]'); sid := (j2->>'snapshot_id')::uuid;
  CHECK('a sold home shown: it goes, sealed', (select status = 'sent' from public.appraisal_views where id = aid) and exists (select 1 from public.appraisal_snapshots where id = sid and sealed_at is not null));
  CHECK('the copy has no closing panel, and the guides', (select not exists (select 1 from jsonb_array_elements(content->'sections') s where s->>'type' = 'closer') and exists (select 1 from jsonb_array_elements(content->'sections') s where s->>'type' = 'docs') from public.appraisal_snapshots where id = sid));
  CHECK('it says how he saw it', (select exists (select 1 from jsonb_array_elements(content->'sections') s where s->>'text' = 'Inspected by video link.') from public.appraisal_snapshots where id = sid));
  REFUSED('sent, so it never changes', format('update public.appraisal_views set setup = setup - ''basic'' where id = %L', aid), 'never changes');

  -- ── an updated version: how he inspected the home is said again ──
  j2 := public.agent_appraisal_new_version(aid); k := (j2->>'appraisal_id')::uuid;
  CHECK('the update is basic, and doesn''t say how he saw it', (select setup->'basic' = 'true'::jsonb and not (setup ? 'inspected') and status = 'draft' from public.appraisal_views where id = k));
  CHECK('nor do its words, and the rest of them are there', (select not exists (select 1 from jsonb_array_elements(sections) s where s->>'text' like 'Inspected%') and sections->0->>'text' = 'Hello' and jsonb_array_length(sections) = 2 from public.appraisal_views where id = k));
  CHECK('the one sent still says it', (select setup->>'inspected' = 'video' from public.appraisal_views where id = aid));
  CHECK('its sale came without its link to the library, as live does it', (select count(*) = 2 and bool_and(sale_id is null) from public.appraisal_comps where appraisal_id = k));
  REFUSED('sent as it is', format('select public.agent_appraisal_send(%L, %L, %L, %L)', k, array['rb-owner@example.com'], 'Your appraisal: RB', 'Hello [the appraisal link]'), 'how you inspected');

  -- ── an ordinary appraisal is as it was ──
  insert into public.properties (address) values ('4 Rbquick Street, Rbvale') returning id into k; insert into public.property_people (property_id, position, legal_name, email, role) values (k, 1, 'Robin Rbowner', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, setup, fields, sections) values (k, 'RB', '4 Rbquick Street, Rbvale', '{"v":1,"method":"deadline","inspected":"person"}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[]') returning id into aid;
  j2 := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'Your appraisal: RB', 'Hello [the appraisal link]');
  CHECK('sent with nothing asked of it, and its closing panel', (select exists (select 1 from jsonb_array_elements(content->'sections') s where s->>'type' = 'closer') from public.appraisal_snapshots where id = (j2->>'snapshot_id')::uuid));

  begin j := public.agent_appraisal_new_version(aid); CHECK('an update of an ordinary one is a copy, as it was', (select setup->>'inspected' = 'person' from public.appraisal_views where id = (j->>'appraisal_id')::uuid)); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nORDINARY UPDATE: ' || sqlerrm; end if; end;

  -- ── a home whose appraisal they already have ──
  j2 := public.agent_quick_list(gen_random_uuid(), k, null, false, '[{"legal_name":"Robin Rbowner","email":"rb-owner@example.com"}]');
  CHECK('no new appraisal, and it says which', j2->>'appraisal_id' = aid::text and (j2->'appraisal_sent'->>'version') = '1' and j2->'appraisal_sent' ? 'sent_at' and (select count(*) from public.appraisal_views where property_id = k) = 1);
  begin perform public.agent_appraisal_withdraw((j2->'appraisal_sent'->>'chain_id')::uuid, 1, 'market', 'RB something has changed.'); j2 := public.agent_quick_list(gen_random_uuid(), k, null, false, '[{"legal_name":"Robin Rbowner","email":"rb-owner@example.com"}]');
    CHECK('withdrawn: a new basic one, on the same agreement', j2->>'appraisal_id' <> aid::text and j2->'appraisal_sent' = 'null'::jsonb and (select config->'quick'->>'appraisal' = j2->>'appraisal_id' from public.agreements where id = (j2->>'agreement_id')::uuid)); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nWITHDRAWN: ' || sqlerrm; end if; end;

  -- ── an agreement already on its way ──
  foreach k0 in array array['sent|with them to sign', 'parked|with their lawyer', 'signed|countersign', 'countersigned|already listed'] loop
    begin update public.agreements set status = split_part(k0, '|', 1) where id = ag; select count(*) into n from public.agreement_people where agreement_id = ag;
      REFUSED('an agreement that is ' || split_part(k0, '|', 1), format('select public.agent_quick_list(%L, %L, null, false, %L)', gen_random_uuid(), pid, '[{"legal_name":"New Rbperson"}]'), split_part(k0, '|', 2));
      begin perform public.agent_quick_list(gen_random_uuid(), pid, null, false, '[{"legal_name":"New Rbperson"}]'); exception when others then get stacked diagnostics k0 = pg_exception_detail; CHECK('and it says which one, to open', k0 = 'agreement ' || ag::text); end;
      CHECK('nobody was added to it', n = (select count(*) from public.agreement_people where agreement_id = ag)); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nOUT: ' || sqlerrm; end if; end; end loop;
  begin update public.agreement_people set signed_at = now() where agreement_id = ag and position = 1; REFUSED('a draft someone has signed', format('select public.agent_quick_list(%L, %L, null, false, %L)', gen_random_uuid(), pid, '[{"legal_name":"New Rbperson"}]'), 'already signed'); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nSIGNED: ' || sqlerrm; end if; end;
  begin update public.agreements set status = 'ended' where id = ag; j2 := public.agent_quick_list(gen_random_uuid(), pid, null, false, '[{"legal_name":"New Rbperson"}]'); CHECK('one that has ended: a new one', j2->>'agreement_id' <> ag::text); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nENDED: ' || sqlerrm; end if; end;

  -- ── the second owner, after the first has signed ──
  insert into auth.users (id, email) values (u2, 'rb-owner@example.com');
  insert into public.properties (address) values ('9 Rbquick Street, Rbvale') returning id into k; insert into public.agreements (property_id, address, status, sent_at) values (k, '9 Rbquick Street, Rbvale', 'sent', now()) returning id into ag;
  insert into public.agreement_people (agreement_id, position, legal_name, pref_name, email, phone) values (ag, 1, 'Robin Rbfirst', 'Robin', 'rb-first@example.com', '') returning id into p1; insert into public.agreement_people (agreement_id, position, legal_name, email, phone, user_id) values (ag, 2, 'Casey Rbsecond', 'rb-owner@example.com', '', u2) returning id into p2;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', u2, 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text, true);
  perform public.vendor_set_legal(ag, 'waive'); perform public.vendor_set_legal(ag, 'have'); perform public.vendor_upsert_person(ag, p1, 'Robin Rbfirst', 'Rob', 'rb-first@example.com', ''); perform public.vendor_send_to_lawyer(ag, 'Pat Rblaw', 'Rb Law', 'pat@rblaw.example', null);
  CHECK('before anyone signs: all of it, as it was', (select legal->>'choice' = 'have' and status = 'parked' from public.agreements where id = ag) and (select pref_name = 'Rob' from public.agreement_people where id = p1) and (select count(*) = 1 from public.lawyer_links where agreement_id = ag));
  update public.agreement_people set signed_at = now() where id = p1; select legal into had from public.agreements where id = ag;
  REFUSED('another answer about legal advice', format('select public.vendor_set_legal(%L, ''waive'')', ag), 'can''t change now');
  perform public.vendor_set_legal(ag, 'have'); CHECK('the same answer again', (select legal = had and status = 'sent' from public.agreements where id = ag));
  REFUSED('sent to a lawyer', format('select public.vendor_send_to_lawyer(%L, ''Pat Rblaw'', ''Rb Law'', ''pat@rblaw.example'', null)', ag), 'already signed'); REFUSED('and by the older one', format('select public.vendor_send_to_lawyer(%L, ''Pat Rblaw'', ''Rb Law'', ''pat@rblaw.example'')', ag), 'already signed');
  CHECK('no link was made, and it is still with them', (select count(*) = 1 from public.lawyer_links where agreement_id = ag) and (select status = 'sent' from public.agreements where id = ag));
  REFUSED('somebody added', format('select public.vendor_upsert_person(%L, null, ''Alex Rbthird'', '''', ''rb-third@example.com'', '''')', ag), 'who is on it can''t change'); REFUSED('their own legal name', format('select public.vendor_upsert_person(%L, %L, ''Casey Rbother'', '''', ''rb-owner@example.com'', '''')', ag, p2), 'who is on it can''t change');
  perform public.vendor_upsert_person(ag, p2, 'Casey Rbsecond', 'Case', 'rb-owner@example.com', '021 555 0101');
  CHECK('what they like to be called, and their phone, still can', (select legal_name = 'Casey Rbsecond' and pref_name = 'Case' and phone = '021 555 0101' from public.agreement_people where id = p2));
  update public.agreement_people set legal_name = '' where id = p2; perform public.vendor_upsert_person(ag, p2, 'Casey Rbsecond', 'Case', 'rb-owner@example.com', ''); CHECK('an empty name can still be filled in', (select legal_name = 'Casey Rbsecond' from public.agreement_people where id = p2));
  update public.agreements set legal = legal - 'choice' where id = ag; perform public.vendor_set_legal(ag, 'waive'); CHECK('no answer yet: it can still be given', (select legal->>'choice' = 'waive' from public.agreements where id = ag)); perform set_config('request.jwt.claims', agent, true);

  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
