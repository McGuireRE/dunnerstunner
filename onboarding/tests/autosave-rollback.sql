-- Migration 113 (saving as you type) tried on made-up people and homes (tests/autosave-rollback.js says how). It raises at the end, so nothing is kept.
-- The answer it raises starts with ROLLBACK and lists any check that failed first.
do $t$
declare bad text[]; n int; r jsonb; ag text; uid uuid := gen_random_uuid(); x text; f text; i int; c0 int; id0 tid;
  ld uuid; who uuid; hm uuid; ld2 uuid; who2 uuid; who3 uuid; ap uuid; tp uuid; gr uuid; pp uuid; ch public.crm_contact_changes; u timestamptz; a jsonb; b jsonb; known text; who4 uuid; who5 uuid;
begin
  known := md5(pg_get_functiondef('public.double_known(text)'::regprocedure));
  execute $mig$__MIGRATION__$mig$;
  select email into ag from public.agents order by created_at limit 1;
  create temp table asres (k text, ok boolean) on commit drop;
  create function pg_temp.ck(k text, ok boolean) returns void language sql as $q$ insert into asres values ($1, coalesce($2, false)) $q$;
  create function pg_temp.no(q text) returns text language plpgsql as $q$ begin execute q; return ''; exception when others then return sqlerrm; end $q$;
  create function pg_temp.tim(em text, uid uuid) returns void language sql as $q$ select set_config('request.jwt.claims', jsonb_build_object('email', em, 'role', 'authenticated', 'aal', 'aal2', 'sub', uid)::text, true) $q$;
  create function pg_temp.lines(c uuid) returns int language sql as $q$ select count(*)::int from public.crm_contact_changes where contact_id = c $q$;

  -- 1. who may call them
  for f in select p.oid::regprocedure::text from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'keep\_%' or p.proname ~ '^agent_.*_keep(_done)?$') loop
    perform pg_temp.ck('not anon: ' || f, not has_function_privilege('anon', f, 'execute'));
    perform pg_temp.ck('Tim only through agent_: ' || f, has_function_privilege('authenticated', f, 'execute') = (f ~ 'agent_'));
    perform pg_temp.ck('search path: ' || f, (select proconfig::text like '%search_path=public%' from pg_proc where oid = f::regprocedure)); end loop;
  perform pg_temp.ck('seven doors', (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^agent_.*_keep(_done)?$') = 7);
  perform pg_temp.ck('the visits are closed', not has_table_privilege('anon', 'public.crm_keep_visits', 'select') and not has_table_privilege('authenticated', 'public.crm_keep_visits', 'select') and (select relrowsecurity from pg_class where oid = 'public.crm_keep_visits'::regclass)
    and not exists (select 1 from pg_constraint where conrelid = 'public.crm_keep_visits'::regclass and contype = 'f'));
  insert into auth.mfa_factors (id, user_id, status) select gen_random_uuid(), null, 'x' where false;
  perform pg_temp.tim('someone@example.com', gen_random_uuid());
  foreach x in array array['agent_lead_keep(gen_random_uuid(), ''{"place":"x"}'', ''{}'')', 'agent_person_keep(gen_random_uuid(), ''{"notes":"x"}'', ''{}'', ''v'')', 'agent_person_keep_done(gen_random_uuid(), ''v'')', 'agent_profile_keep(gen_random_uuid(), ''{"pBed":"3"}'', ''{}'')',
      'agent_appraisal_keep(gen_random_uuid(), now(), ''{}'', null, null, null, null, null)', 'agent_appraisal_template_keep(gen_random_uuid(), now(), ''x'', null, null)', 'agent_agreement_keep(gen_random_uuid(), now(), ''{}'', ''{}'')'] loop
    perform pg_temp.ck('someone else: ' || x, pg_temp.no('select public.' || x) = 'Agent only'); end loop;
  perform pg_temp.tim(ag, uid);
  foreach x in array array['agent_lead_keep(gen_random_uuid(), ''{"place":"x"}'', ''{}'')', 'agent_person_keep(gen_random_uuid(), ''{"notes":"x"}'', ''{}'', ''v'')', 'agent_profile_keep(gen_random_uuid(), ''{"pBed":"3"}'', ''{}'')',
      'agent_appraisal_keep(gen_random_uuid(), now(), ''{}'', null, null, null, null, null)', 'agent_appraisal_template_keep(gen_random_uuid(), now(), ''x'', null, null)', 'agent_appraisal_template_keep(null, now(), ''Rbas new'', null, null)', 'agent_agreement_keep(gen_random_uuid(), now(), ''{}'', ''{}'')'] loop
    perform pg_temp.ck('nothing there: ' || x, pg_temp.no('select public.' || x) like '%not found'); end loop;

  -- 2. a lead
  r := public.agent_lead_create('{"kind":"seller","address":"14 Rbas Sample Street, Mosgiel, Dunedin","name":"Pat Rbasexample","phone":"021 555 0101"}'); ld := (r->>'id')::uuid; who := (r->'person'->>'contact_id')::uuid; hm := (r->>'property_id')::uuid;
  r := public.agent_lead_create('{"kind":"buyer","place":"Rbas Bay"}'); ld2 := (r->>'id')::uuid;
  select place into x from public.leads where id = ld;
  r := public.agent_lead_keep(ld, '{"notes":"  Roof\nredone "}', '{"notes":""}'); perform pg_temp.ck('a lead''s notes ' || r::text, (r->>'ok')::boolean and r->'now'->>'notes' = 'Roof redone' and (select notes = 'Roof redone' and place = x from public.leads where id = ld));
  r := public.agent_lead_keep(ld, '{"notes":"Roof\nredone"}', '{"notes":"  Roof"}'); perform pg_temp.ck('his own words, their answer lost ' || r::text, (r->>'ok')::boolean);
  r := public.agent_lead_keep(ld, '{"notes":"Mine","said":"Soon"}', '{"notes":"Roof","said":""}'); perform pg_temp.ck('changed on two devices ' || r::text, r = '{"ok":false,"stale":{"notes":"Roof redone"}}'::jsonb and (select notes = 'Roof redone' and said = '' from public.leads where id = ld));
  r := public.agent_lead_keep(ld, '{"said":"Soon"}', '{"said":""}'); perform pg_temp.ck('another box is no clash', (r->>'ok')::boolean and (select said = 'Soon' and notes = 'Roof redone' from public.leads where id = ld));
  r := public.agent_lead_keep(ld, '{"want_motivation":"Downsizing","want_price_expectation":"720000"}', '{"want_motivation":"","want_price_expectation":""}');
  r := public.agent_lead_keep(ld, '{"want_timeframe":"Autumn"}', '{"want_timeframe":""}'); perform pg_temp.ck('a want, a box at a time ' || r::text, r->'now'->>'want_price_expectation' = '720000' and public.lead_want_json(ld) @> '{"motivation":"Downsizing","timeframe":"Autumn","price_expectation":720000}');
  update public.crm_profiles set price_expectation = 720000.00 where lead_id = ld; r := public.agent_lead_keep(ld, '{"want_price_expectation":"730000"}', '{"want_price_expectation":"720000"}'); perform pg_temp.ck('720000.00 is 720000 ' || r::text, (r->>'ok')::boolean and public.lead_want_json(ld)->>'price_expectation' = '730000');
  update public.crm_profiles set price_expectation = 730000.5 where lead_id = ld; perform pg_temp.ck('a figure with cents is never emptied by another box', pg_temp.no(format('select public.agent_lead_keep(%L, ''{"want_timeframe":"Winter"}'', ''{"want_timeframe":"Autumn"}'')', ld)) like 'Type the price%' and public.lead_want_json(ld)->>'price_expectation' = '730000.5' and (public.agent_lead_keep(ld, '{"want_price_expectation":"730000"}', '{"want_price_expectation":"730000.5"}')->>'ok')::boolean);
  select ctid into id0 from public.leads where id = ld; perform public.agent_lead_keep(ld, '{"said":"Soon"}', '{"said":"Soon"}'); perform pg_temp.ck('nothing changed, nothing written', (select ctid = id0 from public.leads where id = ld));
  foreach x in array array['{"address":"1 Other Street"}', '{"source":"x"}', '{"name":"x"}', '{"place":{"a":1}}', '{}', '[]', 'null'] loop perform pg_temp.ck('a lead has no such box ' || x, pg_temp.no(format('select public.agent_lead_keep(%L, %L, ''{}'')', ld, x)) = 'Nothing to save'); end loop;
  perform pg_temp.ck('what was there must be said', pg_temp.no(format('select public.agent_lead_keep(%L, ''{"said":"x"}'', null)', ld)) like 'Say what%');
  foreach x in array array['{"want_price_expectation":"720k"}', '{"want_price_expectation":"about 700000"}', '{"want_price_expectation":"700000.50"}', '{"want_bedrooms_min":"three"}'] loop
    perform pg_temp.ck('not a figure: ' || x, pg_temp.no(format('select public.agent_lead_keep(%L, %L, %L)', ld, x, '{"want_price_expectation":"730000","want_bedrooms_min":""}')) like 'Type %as a number%' and public.lead_want_json(ld)->>'price_expectation' = '730000'); end loop;
  perform pg_temp.ck('too long, as today', pg_temp.no(format('select public.agent_lead_keep(%L, %L, ''{"told_by":""}'')', ld, jsonb_build_object('told_by', repeat('x', 201)))) like 'That is too long%');
  perform pg_temp.ck('a want needs a person, as today', pg_temp.no(format('select public.agent_lead_keep(%L, ''{"want_note":"x"}'', ''{"want_note":""}'')', ld2)) = 'Add the person first');
  r := public.agent_lead_create('{"kind":"buyer","place":"Rbas Hill","name":"Kim Rbasexample"}'); ld2 := (r->>'id')::uuid; who2 := (r->'person'->>'contact_id')::uuid;
  r := public.agent_lead_keep(ld2, '{"want_suburbs":"Mosgiel,  Roslyn ,","want_bedrooms_min":"3"}', '{}'); r := public.agent_lead_keep(ld2, '{"want_suburbs":"Mosgiel, Roslyn, Kew"}', '{"want_suburbs":"Mosgiel,Roslyn"}');
  perform pg_temp.ck('areas ' || r::text, r->'now'->>'want_suburbs' = 'Mosgiel, Roslyn, Kew' and public.lead_want_json(ld2) @> '{"suburbs":["Mosgiel","Roslyn","Kew"],"bedrooms_min":3}' and jsonb_array_length(public.lead_want_json(ld2)->'suburbs') = 3);

  -- 3. a person: one line for a visit, whatever he paused for
  c0 := pg_temp.lines(who);
  r := public.agent_person_keep(who, '{"notes":"Li"}', '{"notes":""}', 'v1'); r := public.agent_person_keep(who, '{"notes":"Likes a"}', '{"notes":"Li"}', 'v1'); r := public.agent_person_keep(who, '{"notes":"Likes a view","sell_motivation":"Down"}', '{"notes":"Likes a","sell_motivation":""}', 'v1');
  r := public.agent_person_keep(who, '{"sell_motivation":"Downsizing"}', '{"sell_motivation":"Down"}', 'v1'); perform pg_temp.ck('kept as he types ' || r::text, r->'now'->>'notes' = 'Likes a view' and r->'now'->>'sell_motivation' = 'Downsizing' and (select notes = 'Likes a view' from public.crm_contacts where id = who));
  perform pg_temp.ck('and no line yet', pg_temp.lines(who) = c0 and (select count(*) from public.crm_keep_visits where contact_id = who) = 2);
  perform public.agent_person_keep_done(who, 'other'); perform pg_temp.ck('another visit ending is not this one', pg_temp.lines(who) = c0);
  perform public.agent_person_keep_done(who, 'v1'); perform public.agent_person_keep_done(who, 'v1'); perform pg_temp.ck('one line each, once', pg_temp.lines(who) = c0 + 2 and not exists (select 1 from public.crm_keep_visits where contact_id = who));
  select * into ch from public.crm_contact_changes where contact_id = who and what = 'notes' order by at desc limit 1; perform pg_temp.ck('from where the visit began', ch.label = 'Notes added' and ch.before = '{"notes":null}' and ch.after = '{"notes":"Likes a view"}' and to_jsonb(ch)->>'by' = ag);
  perform pg_temp.ck('and it can be undone', public.contact_change_can_undo(ch.id)); perform public.agent_person_change_undo(ch.id); perform pg_temp.ck('undone', (select notes is null from public.crm_contacts where id = who));
  select * into ch from public.crm_contact_changes where contact_id = who and what = 'want' order by at desc limit 1; perform pg_temp.ck('the want''s line ' || ch.label, ch.label = 'What they want (selling) added' and ch.before = '{}' and ch.after->>'motivation' = 'Downsizing' and ch.target = (ch.after->>'id')::uuid and public.contact_change_can_undo(ch.id));
  perform public.agent_person_change_undo(ch.id); perform pg_temp.ck('the want undone', (select motivation is null from public.crm_profiles where id = ch.target));
  -- cut short and back within half an hour, here or on another device: it goes on, and is one line. After that it has ended, and its line is written
  c0 := pg_temp.lines(who); perform public.agent_person_keep(who, '{"notes":"A"}', '{"notes":""}', 'v2'); r := public.agent_person_keep(who, '{"notes":"AB"}', '{"notes":"A"}', 'v3'); r := public.agent_person_keep(who, '{"notes":"ABC"}', '{"notes":"AB"}', 'v2'); r := public.agent_person_keep(who, '{"notes":"ABCD"}', '{"notes":"ABC"}', 'v3');
  perform pg_temp.ck('two devices in turn: no line yet', pg_temp.lines(who) = c0 and (select count(*) = 1 and bool_and(visit = 'v3') from public.crm_keep_visits where contact_id = who)); perform public.agent_person_keep_done(who, 'v2'); perform pg_temp.ck('the first leaving ends nothing', pg_temp.lines(who) = c0);
  perform public.agent_person_keep_done(who, 'v3'); select * into ch from public.crm_contact_changes where contact_id = who and what = 'notes' order by at desc limit 1; perform pg_temp.ck('and one line at the end', pg_temp.lines(who) = c0 + 1 and ch.before = '{"notes":null}' and ch.after = '{"notes":"ABCD"}');
  perform public.agent_person_keep(who, '{"notes":"A"}', '{"notes":"ABCD"}', 'v2'); update public.crm_keep_visits set last_at = now() - interval '31 minutes' where contact_id = who; perform public.agent_person_keep(who, '{"notes":"AB"}', '{"notes":"A"}', 'v3'); perform pg_temp.ck('half an hour on, the visit before is written', pg_temp.lines(who) = c0 + 2);
  perform public.agent_person_keep(who, '{"notes":"A"}', '{"notes":"AB"}', 'v3'); perform public.agent_person_keep_done(who, 'v3'); perform pg_temp.ck('back where it began: no line', pg_temp.lines(who) = c0 + 2);
  perform public.agent_person_keep(who, '{"notes":"AZ"}', '{"notes":"A"}', 'v3'); perform pg_temp.ck('a save that changes nothing ends nothing', (public.agent_person_keep(who, '{"notes":"AZ"}', '{"notes":"AZ"}', 'v8')->>'ok')::boolean and (select bool_and(visit = 'v3') from public.crm_keep_visits where contact_id = who));
  update public.crm_keep_visits set writer = 'someone.else@example.com' where contact_id = who; perform public.agent_person_keep(who, '{"notes":"A"}', '{"notes":"AZ"}', 'v3b'); perform pg_temp.ck('another sign-in''s visit is its own', pg_temp.lines(who) = c0 + 3); perform public.agent_person_keep_done(who, 'v3b'); perform pg_temp.ck('and so is his', pg_temp.lines(who) = c0 + 4);
  -- one cut short on somebody else is written the next time anything is kept; and one whose person has gone just goes
  insert into public.crm_contacts (display_name) values ('Ash Rbasexample') returning id into who4; perform public.agent_person_keep(who4, '{"notes":"Cut short"}', '{"notes":""}', 'w1'); perform public.agent_person_keep(who, '{"notes":"A1"}', '{"notes":"A"}', 'v3c'); perform pg_temp.ck('one under way elsewhere is left', pg_temp.lines(who4) = 0);
  update public.crm_keep_visits set last_at = now() - interval '2 hours' where contact_id = who4; insert into public.crm_keep_visits (contact_id, visit, what, was, last, last_at) values (gen_random_uuid(), 'gone', 'notes', '{"notes":null}', '{"notes":"x"}', now() - interval '3 hours');
  perform public.agent_person_keep(who, '{"notes":"A"}', '{"notes":"A1"}', 'v3c'); perform public.agent_person_keep_done(who, 'v3c');
  perform pg_temp.ck('cut short elsewhere: written, and dated when it was', (select count(*) = 1 and max(at) < now() - interval '1 hour' from public.crm_contact_changes where contact_id = who4) and not exists (select 1 from public.crm_keep_visits));
  -- changed on another page and put back again part way: three lines, not one that hides the other two
  c0 := pg_temp.lines(who); perform public.agent_person_keep(who, '{"notes":"Aa"}', '{"notes":"A"}', 'v3d'); perform public.agent_contact_save(who, '{"notes":"Other"}'); perform public.agent_contact_save(who, '{"notes":"Aa"}'); perform public.agent_person_keep(who, '{"notes":"A"}', '{"notes":"Aa"}', 'v3d'); perform public.agent_person_keep_done(who, 'v3d');
  perform pg_temp.ck('changed and put back: every line in order', (select string_agg(coalesce(z.before->>'notes', '') || '>' || coalesce(z.after->>'notes', ''), '|' order by z.at) from (select * from public.crm_contact_changes where contact_id = who and what = 'notes' order by at desc limit 4) z) = 'A>Aa|Aa>Other|Other>Aa|Aa>A' and pg_temp.lines(who) = c0 + 4);
  -- something else changes it part way: each keeps its own line, in order, and only the last can be undone
  c0 := pg_temp.lines(who); perform public.agent_person_keep(who, '{"notes":"A B"}', '{"notes":"A"}', 'v4'); perform public.agent_contact_save(who, '{"notes":"A B C"}'); r := public.agent_person_keep(who, '{"notes":"Mine"}', '{"notes":"A B"}', 'v4'); perform pg_temp.ck('a clash ' || r::text, r = '{"ok":false,"stale":{"notes":"A B C"}}'::jsonb);
  perform public.agent_person_keep(who, '{"notes":"A B C D"}', '{"notes":"A B C"}', 'v4'); perform public.agent_person_keep_done(who, 'v4');
  perform pg_temp.ck('three lines, end to end', (select string_agg(coalesce(z.before->>'notes', '') || '>' || coalesce(z.after->>'notes', ''), '|' order by z.at) from (select * from public.crm_contact_changes where contact_id = who and what = 'notes' order by at desc limit 3) z) = 'A>A B|A B>A B C|A B C>A B C D' and pg_temp.lines(who) = c0 + 3);
  perform pg_temp.ck('only the newest undoes', (select array_agg(public.contact_change_can_undo(z.id) order by z.at desc) from (select * from public.crm_contact_changes where contact_id = who and what = 'notes' order by at desc limit 3) z) = array[true, false, false]);
  -- an earlier line can't be undone over words of an open visit
  perform public.agent_person_keep(who, '{"notes":"A B C D E"}', '{"notes":"A B C D"}', 'v5'); select * into ch from public.crm_contact_changes where contact_id = who and what = 'notes' order by at desc limit 1; perform pg_temp.ck('not over an open visit', not public.contact_change_can_undo(ch.id)); perform public.agent_person_keep_done(who, 'v5');
  -- the same want, by a save and by keeping: the same record, the same line
  insert into public.crm_contacts (display_name) values ('Lee Rbasexample') returning id into who3;
  foreach x in array array['{"type":"buyer","price_min":"400000","price_max":"650000","bedrooms_min":"3","suburbs":["Mosgiel","Kew"],"note":"Sun and a garage"}', '{"type":"seller","motivation":"Moving","timeframe":"Autumn","price_expectation":"720000","note":"Quietly"}'] loop
    a := x::jsonb; f := case when a->>'type' = 'buyer' then 'buy_' else 'sell_' end;
    perform public.agent_contact_save(who2, jsonb_build_object('want', a));
    select jsonb_object_agg(f || key, case when key = 'suburbs' then to_jsonb('Mosgiel, Kew'::text) else value end) into b from jsonb_each(a) where key <> 'type'; perform public.agent_person_keep(who3, b, '{}', 'p1'); perform public.agent_person_keep_done(who3, 'p1');
    select z.after - 'id' - 'contact_id' || jsonb_build_object('l', z.label, 'b', z.before, 'w', z.what) into a from public.crm_contact_changes z where z.contact_id = who2 order by z.at desc limit 1;
    select z.after - 'id' - 'contact_id' || jsonb_build_object('l', z.label, 'b', z.before, 'w', z.what) into b from public.crm_contact_changes z where z.contact_id = who3 order by z.at desc limit 1;
    perform pg_temp.ck('as a save leaves it: ' || a::text || b::text, a = b); end loop;
  foreach x in array array['{"name":"x"}', '{"temperature":"warming"}', '{"consent":"x"}', '{"phone":"1"}', '{"sell_type":"x"}', '{}'] loop perform pg_temp.ck('a person has no such box ' || x, pg_temp.no(format('select public.agent_person_keep(%L, %L, ''{}'', ''v'')', who, x)) = 'Nothing to save'); end loop;
  perform pg_temp.ck('a visit has a name', pg_temp.no(format('select public.agent_person_keep(%L, ''{"notes":"x"}'', ''{}'', '''')', who)) = 'Nothing to save');
  foreach x in array array['{"buy_price_min":"400k"}', '{"buy_price_max":"-1"}', '{"sell_price_expectation":"1234567890"}', '{"buy_bedrooms_min":"3+"}'] loop perform pg_temp.ck('not a figure: ' || x, pg_temp.no(format('select public.agent_person_keep(%L, %L, ''{}'', ''v'')', who2, x)) like 'Type %as a number%'); end loop;
  update public.crm_profiles set price_min = 400000.50 where contact_id = who2 and profile_type = 'buyer' and lead_id is null; perform public.agent_person_keep(who2, '{"buy_note":"Sun"}', '{"buy_note":"Sun and a garage"}', 'v'); perform pg_temp.ck('a figure with cents is left alone', (select price_min = 400000.50 and price_max = 650000 and bedrooms_min = 3 from public.crm_profiles where contact_id = who2 and profile_type = 'buyer' and lead_id is null));
  perform public.agent_person_keep(who2, '{"buy_price_min":"","buy_bedrooms_min":""}', '{"buy_price_min":"400000.5","buy_bedrooms_min":"3"}', 'v'); perform pg_temp.ck('and emptied when he empties it', (select price_min is null and bedrooms_min is null and price_max = 650000 from public.crm_profiles where contact_id = who2 and profile_type = 'buyer' and lead_id is null)); perform public.agent_person_keep_done(who2, 'v');
  -- two records of one person are joined while a visit to each is open: it isn't in the way, and each line goes in its own record's history
  insert into public.crm_contacts (display_name) values ('Jo Rbasexample') returning id into who4; insert into public.crm_contacts (display_name) values ('Jo Rbasexample') returning id into who5;
  perform public.agent_person_keep(who4, '{"notes":"Kept one"}', '{"notes":""}', 'j1'); perform public.agent_person_keep(who5, '{"notes":"The other","buy_note":"A garage"}', '{"notes":"","buy_note":""}', 'j2');
  perform pg_temp.ck('nothing strange points at them ' || public.double_strangers('person', who5), public.double_strangers('person', who5) = '' and public.double_strangers('person', who4) = '');
  insert into public.crm_contact_methods (contact_id, kind, value, value_norm) values (who4, 'mobile', '021 555 0177', '0215550177'), (who5, 'mobile', '021 555 0177', '0215550177'); r := public.agent_double_get('person', who4, who5); r := public.agent_person_double_join(who4, who5, r->>'seen'); perform pg_temp.ck('joined with visits open ' || left(r::text, 300), r->>'state' = 'joined');
  perform public.agent_person_keep_done(who5, 'j2'); perform pg_temp.ck('the one that went keeps its lines', pg_temp.lines(who5) = 2 and not exists (select 1 from public.crm_keep_visits where contact_id = who5));
  select notes into x from public.crm_contacts where id = who4; r := public.agent_person_keep(who4, jsonb_build_object('notes', x || ' and more'), jsonb_build_object('notes', x), 'j1'); perform public.agent_person_keep_done(who4, 'j1'); perform pg_temp.ck('and typing goes on, on the one kept ' || x, (r->>'ok')::boolean and x like 'Kept one%The other%' and (select z.before->>'notes' = x and z.after->>'notes' = replace(x, E'\n', ' ') || ' and more' from public.crm_contact_changes z where z.contact_id = who4 and z.what = 'notes' order by z.at desc limit 1));
  perform pg_temp.ck('and the one that went takes no more', pg_temp.no(format('select public.agent_person_keep(%L, ''{"notes":"x"}'', ''{}'', ''v'')', who5)) = 'Person not found');
  -- notes a join made longer than the limit: shortened, never grown
  update public.crm_contacts set notes = repeat('x', 21000) where id = who3; perform pg_temp.ck('never grown', pg_temp.no(format('select public.agent_person_keep(%L, %L, %L, ''v'')', who3, jsonb_build_object('notes', repeat('x', 21001)), jsonb_build_object('notes', repeat('x', 21000)))) like 'That is too long%');
  r := public.agent_person_keep(who3, jsonb_build_object('notes', repeat('x', 20500)), jsonb_build_object('notes', repeat('x', 21000)), 'v'); perform pg_temp.ck('shortened', (select length(notes) = 20500 from public.crm_contacts where id = who3));
  update public.crm_contacts set archived_at = now() where id = who3; perform pg_temp.ck('archived', pg_temp.no(format('select public.agent_person_keep(%L, ''{"notes":"x"}'', ''{}'', ''v'')', who3)) = 'Person not found');
  perform public.agent_person_keep_done(who3, 'v'); perform pg_temp.ck('though its line is still written', not exists (select 1 from public.crm_keep_visits where contact_id = who3) and (select what = 'notes' from public.crm_contact_changes where contact_id = who3 order by at desc limit 1));

  -- 4. a home's facts
  select count(*) into c0 from public.property_fact_values where property_id = hm;
  r := public.agent_profile_keep(hm, '{"pBed":"3","title_ref":"RB1/234","owners_on_title":"P Rbasexample"}', '{"pBed":"","title_ref":"","owners_on_title":""}');
  perform pg_temp.ck('facts ' || r::text, r->'now' @> '{"pBed":"3","title_ref":"RB1/234","owners_on_title":"P Rbasexample"}' and (select title_ref = 'RB1/234' and owners_on_title = 'P Rbasexample' and description->>'pBed' = '3' from public.properties where id = hm));
  perform pg_temp.ck('an entry each, and none for the owners', (select count(*) from public.property_fact_values where property_id = hm) = c0 + 2 and (select count(*) from public.property_profile where property_id = hm and key in ('pBed', 'title_ref')) = 2);
  r := public.agent_profile_keep(hm, '{"pBed":"3"}', '{"pBed":"3"}'); perform pg_temp.ck('unchanged: no entry', (select count(*) from public.property_fact_values where property_id = hm) = c0 + 2);
  r := public.agent_profile_keep(hm, '{"pBed":"4","pHeat":"Heat pump"}', '{"pBed":"2","pHeat":""}'); perform pg_temp.ck('two devices ' || r::text, r = '{"ok":false,"stale":{"pBed":"3"}}'::jsonb and (select not description ? 'pHeat' from public.properties where id = hm));
  r := public.agent_profile_keep(hm, '{"pBed":"","owners_on_title":""}', '{"pBed":"3","owners_on_title":"P Rbasexample"}'); perform pg_temp.ck('cleared ' || r::text, (select not description ? 'pBed' and owners_on_title is null and title_ref = 'RB1/234' from public.properties where id = hm));
  foreach x in array array['{"address":"1 Other Street"}', '{"capital_value":"1"}', '{"pLove":"x"}', '{"stage":"x"}'] loop perform pg_temp.ck('not a box here ' || x, pg_temp.no(format('select public.agent_profile_keep(%L, %L, ''{}'')', hm, x)) = 'Nothing to save'); end loop;

  -- 5. an appraisal's set-up, and a template
  insert into public.appraisal_views (title, address, setup, status) values ('Rbas', '14 Rbas Sample Street', '{"v":1}', 'draft') returning id, updated_at into ap, u;
  r := public.agent_appraisal_keep(ap, u - interval '1 microsecond', '{"v":1,"note":"Theirs"}', null, null, null, null, null); perform pg_temp.ck('moved since ' || r::text, r = '{"ok":false,"moved":true}'::jsonb and (select setup = '{"v":1}' from public.appraisal_views where id = ap));
  r := public.agent_appraisal_keep(ap, u, '{"v":1,"note":"Hello"}', null, null, null, null, 'Mine'); perform pg_temp.ck('kept ' || left(r::text, 200), (r->>'ok')::boolean and r->'row'->'setup'->>'note' = 'Hello' and r->'row'->>'private_notes' = 'Mine' and r->'row'->>'title' = 'Rbas' and r->'row'->>'status' = 'draft');
  perform pg_temp.ck('and the time it gives back is the one it needs', (r->'row'->>'updated_at')::timestamptz = (select updated_at from public.appraisal_views where id = ap));
  perform pg_temp.ck('a range the wrong way round, as today', pg_temp.no(format('select public.agent_appraisal_keep(%L, %L, null, ''{"ranges":[{"key":"a","low":5,"high":4}]}'', null, null, null, null)', ap, u)) like 'The low figure must be below%');
  perform set_config('app.appraisal_send', 'on', true); update public.appraisal_views set status = 'sent' where id = ap; perform set_config('app.appraisal_send', '', true);
  perform pg_temp.ck('sent', pg_temp.no(format('select public.agent_appraisal_keep(%L, %L, ''{"v":2}'', null, null, null, null, null)', ap, u)) like 'This appraisal has been sent%' and pg_temp.no(format('select public.agent_appraisal_keep(%L, now() - interval ''1 day'', ''{"v":2}'', null, null, null, null, null)', ap)) like 'This appraisal has been sent%');
  r := public.agent_appraisal_template_save(null, 'Rbas template', array['Mosgiel'], '{"v":1}'); tp := (r->>'id')::uuid; u := (r->>'updated_at')::timestamptz;
  r := public.agent_appraisal_template_keep(tp, u - interval '1 second', 'Other', null, null); perform pg_temp.ck('a template moved', r = '{"ok":false,"moved":true}'::jsonb);
  r := public.agent_appraisal_template_keep(tp, u, 'Rbas renamed', array['Mosgiel', 'Kew'], null); perform pg_temp.ck('a template kept', r->'row'->>'name' = 'Rbas renamed' and jsonb_array_length(r->'row'->'suburbs') = 2);
  perform pg_temp.ck('it needs its name, as today', pg_temp.no(format('select public.agent_appraisal_template_keep(%L, %L, '' '', null, null)', tp, u)) = 'Give the template a name');
  update public.appraisal_templates set archived_at = now() where id = tp; perform pg_temp.ck('an archived one', pg_temp.no(format('select public.agent_appraisal_template_keep(%L, now() - interval ''1 day'', ''x'', null, null)', tp)) like 'This template is archived%');

  -- 6. a draft agreement: its terms only, and only while nobody else can see it
  insert into public.agreements (ref, property_id, address, config, answers) values ('RBAS-TEST', hm, '14 Rbas Sample Street, Mosgiel, Dunedin', '{"flat":"9000"}', '{"pBed":"3"}') returning id, updated_at into gr, u;
  insert into public.agreement_people (agreement_id, legal_name, email) values (gr, 'Pat Rbasexample', 'pat.rbas@example.com') returning id into pp;
  r := public.agent_agreement_keep(gr, u - interval '1 second', '{"flat":"1"}', '{}'); perform pg_temp.ck('an agreement moved', r = '{"ok":false,"moved":true}'::jsonb);
  r := public.agent_agreement_keep(gr, u, '{"flat":"9500","owners":"P R"}', '{"pBed":"4"}'); perform pg_temp.ck('its terms ' || left(r::text, 300), r->'row'->'config'->>'flat' = '9500' and r->'row'->'answers'->>'pBed' = '4' and r->'row'->>'status' = 'draft' and r->'row'->>'address' like '14 Rbas%');
  select ctid into id0 from public.agreements where id = gr; perform public.agent_agreement_keep(gr, u, '{"flat":"9500","owners":"P R"}', '{"pBed":"4"}'); perform pg_temp.ck('unchanged: not written', (select ctid = id0 from public.agreements where id = gr));
  foreach x in array array['null, ''{}''', '''{}'', null', '''[]'', ''{}''', '''{}'', ''"x"'''] loop perform pg_temp.ck('not terms ' || x, pg_temp.no(format('select public.agent_agreement_keep(%L, %L, %s)', gr, u, x)) = 'Nothing to save'); end loop;
  insert into public.lawyer_links (agreement_id, lawyer_name, email) values (gr, 'A Lawyer', 'law.rbas@example.com'); perform pg_temp.ck('a lawyer has it', pg_temp.no(format('select public.agent_agreement_keep(%L, %L, ''{"flat":"1"}'', ''{}'')', gr, u)) like 'Someone else can see%'); delete from public.lawyer_links where agreement_id = gr;
  update public.agreements set status = 'sent' where id = gr; perform pg_temp.ck('it is sent', pg_temp.no(format('select public.agent_agreement_keep(%L, %L, ''{"flat":"1"}'', ''{}'')', gr, u)) like 'Someone else can see%'); update public.agreements set status = 'draft' where id = gr;
  update public.agreement_people set signed_at = now() where id = pp; perform pg_temp.ck('someone has signed', pg_temp.no(format('select public.agent_agreement_keep(%L, %L, ''{"flat":"1"}'', ''{}'')', gr, u)) like 'Someone else can see%');

  -- 7. a function that updates or deletes with no WHERE is refused through the live address (safeupdate), so none may
  perform pg_temp.ck('every write says which row', not exists (select 1 from pg_proc p, regexp_split_to_table(regexp_replace(p.prosrc, '--[^\n]*', '', 'g'), ';') s where p.pronamespace = 'public'::regnamespace and (p.proname like 'keep\_%' or p.proname ~ '^agent_.*_keep(_done)?$') and s ~* '\m(update public|delete from)\M' and s !~* '\mwhere\M'));
  -- 8. the undo: an open visit's line is written, and nothing of 113 is left
  c0 := pg_temp.lines(who); perform public.agent_person_keep(who, '{"notes":"Last words"}', jsonb_build_object('notes', (select notes from public.crm_contacts where id = who)), 'v9');
  execute $und$__UNDO__$und$;
  perform pg_temp.ck('undo keeps the line', pg_temp.lines(who) = c0 + 1 and (select notes = 'Last words' from public.crm_contacts where id = who));
  perform pg_temp.ck('double_known as it was', md5(pg_get_functiondef('public.double_known(text)'::regprocedure)) = known);
  perform pg_temp.ck('undo leaves nothing', to_regclass('public.crm_keep_visits') is null and not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'keep\_%' or p.proname ~ '^agent_.*_keep(_done)?$')));

  select count(*), array_agg(k) filter (where not ok) into n, bad from asres;
  raise exception 'ROLLBACK % of % failed %', coalesce(cardinality(bad), 0), n, coalesce(array_to_string(bad, E'\n'), '');
end $t$;
