-- Rollback test for the directory migration (lawyers and agents; tests/directory-rollback.js puts the migration inside the block). One
-- statement applies it, runs the checks and then raises, which undoes it all: nothing is kept. Each check ends "true"; "false" means
-- something was wrong; the first line counts them. Everything in it is invented (people, firms and agencies named Rb..., emails at
-- example.com, phones 03 999 9xxx, licence numbers 999xxxxx). It reads the agents table (who may sign in) for one email and writes to
-- no table that was there before. It prints true or false only. On live it waits at most 3 seconds for any lock, then stops with
-- everything as it was.
do $t$
declare out text := ''; j jsonb; j2 jsonb; b jsonb; ok boolean; snap text; snap2 text; r record; n integer; t0 timestamptz; ms integer;
  td date := (now() at time zone 'Pacific/Auckland')::date; d1 date; d2 date; d3 date; d4 date;
  la uuid; lb uuid; lc uuid; ld uuid; fa uuid; fb uuid; pa uuid; pb uuid; ag uuid; x uuid; rows_ jsonb; e text;
  tabs text[] := array['law_firms', 'lawyers', 'agencies', 'licensees', 'directory_corrections', 'directory_runs'];
  tims text[] := array['agent_directory', 'agent_directory_refresh', 'agent_directory_correct', 'agent_directory_uncorrect'];
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  others_before text; others_after text; rels_before text; rels_after text; ag_before text; ag_after text;
begin
  perform set_config('lock_timeout', '3s', true);
  if to_regclass('public.lawyers') is not null or to_regclass('public.licensees') is not null then raise exception 'STOPPED: the directory is here already, so nothing was run'; end if;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select md5(coalesce((select string_agg(c.oid::text || c.relname || coalesce(c.relacl::text, '') || c.relrowsecurity::text, ',' order by c.oid) from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v', 'S')), '')
    || coalesce((select string_agg(to_jsonb(y)::text, ',' order by y.schemaname, y.tablename, y.policyname) from pg_policies y), '')
    || coalesce((select string_agg(pg_get_triggerdef(t.oid), ',' order by t.oid) from pg_trigger t where not t.tgisinternal), '')) into rels_before;
  select md5(coalesce(string_agg(to_jsonb(a)::text, ',' order by to_jsonb(a)::text), '')) into ag_before from public.agents a;

  $mig$__MIGRATION__$mig$;

  -- ── additive, and who may do what ──
  select md5(string_agg(md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into others_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname !~ '^(agent_)?directory(_|$)';
  select md5(coalesce((select string_agg(c.oid::text || c.relname || coalesce(c.relacl::text, '') || c.relrowsecurity::text, ',' order by c.oid) from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v', 'S')
        and not (c.relname = any (tabs)) and c.relname not in (select u || '_seq_seq' from unnest(tabs) u)), '')
    || coalesce((select string_agg(to_jsonb(y)::text, ',' order by y.schemaname, y.tablename, y.policyname) from pg_policies y where not (y.schemaname = 'public' and y.tablename = any (tabs))), '')
    || coalesce((select string_agg(pg_get_triggerdef(t.oid), ',' order by t.oid) from pg_trigger t where not t.tgisinternal), '')) into rels_after;
  out := out || 'no other function, table, policy, trigger or grant changed: ' || (others_before = others_after and rels_before = rels_after) || '; ';
  select bool_and(c.relrowsecurity and has_table_privilege('authenticated', c.oid, 'select') and not has_table_privilege('authenticated', c.oid, 'insert, update, delete, truncate, references, trigger')
      and not has_table_privilege('anon', c.oid, 'select, insert, update, delete, truncate, references, trigger') and not has_table_privilege('service_role', c.oid, 'insert, update, delete, truncate')
      and (select count(*) = 1 and bool_and(y.cmd = 'SELECT' and y.qual ~ 'is_agent') from pg_policies y where y.schemaname = 'public' and y.tablename = c.relname)) and count(*) = 6
    into ok from pg_class c where c.relnamespace = 'public'::regnamespace and c.relname = any (tabs);
  out := out || 'all six tables have row security, one read policy for Tim, and nobody writes to them directly: ' || ok || '; ';
  select count(*) = 4 and bool_and(p.prosecdef and p.proconfig = array['search_path=public'] and has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute')
      and p.prosrc ~ '^[^;]*(;[^;]*)*?begin\s+if not public\.is_agent\(\) then raise') into ok from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims);
  out := out || 'Tim''s four functions: security definer, is_agent checked first, closed to anon: ' || ok || '; ';
  select bool_and(not has_function_privilege('anon', p.oid, 'execute') and not has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('service_role', p.oid, 'execute') and p.proconfig = array['search_path=public'])
    and count(*) = 24 into ok from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^directory_';
  out := out || 'the twenty-four helpers are nobody''s to call: ' || ok || '; ';
  select count(*) = 15 and bool_and(not has_sequence_privilege(q.r, c.oid, 'usage, select, update')) into ok from pg_class c cross join unnest(array['anon', 'authenticated', 'service_role']) q(r)
   where c.relnamespace = 'public'::regnamespace and c.relkind = 'S' and c.relname in (select u || '_seq_seq' from unnest(tabs) u);
  out := out || 'nor are the five filing order sequences: ' || ok || '; ';
  foreach e in array array['', stranger] loop
    perform set_config('request.jwt.claims', e, true); n := 0;
    begin perform public.agent_directory('lawyers'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_directory_refresh('{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_directory_correct('lawyer', gen_random_uuid(), 'phone', '"1"'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_directory_uncorrect('lawyer', gen_random_uuid(), 'phone'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    out := out || case when e = '' then 'nobody signed in' else 'someone who isn''t Tim' end || ' is refused by all four: ' || (n = 4) || '; ';
  end loop;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_directory('lawyers'); j2 := public.agent_directory('agents');
  out := out || 'empty at first, with no last refresh: ' || (j->'rows' = '[]' and j->'last' = 'null' and (j->'stored'->>'people')::int = 0 and j2->'rows' = '[]' and (j2->>'total')::int = 0) || '; ';
  out := out || 'names fold case, macrons, punctuation and spacing: ' || (public.directory_fold('  M' || U&'\0101' || 'ia-Jane   O' || U&'\2019' || 'RBTEST ') = public.directory_fold('maia jane orbtest') and public.directory_fold('Rb & Co.') = public.directory_fold('rb AND co')) || '; ';

  -- ── the lawyers: the first load ──
  d1 := td - 40; d2 := td - 30; d3 := td - 20; d4 := td - 10;
  rows_ := jsonb_build_array(
    jsonb_build_object('name', 'Anna Rbtest', 'firm', 'Rb & Partners', 'areas', jsonb_build_array('Trusts', 'Property'), 'phone', '03 999 9001', 'email', 'anna@example.com', 'address', '1 Rbtest Street', 'postal_address', 'PO Box 9991', 'firm_phone', '03 999 9000', 'firm_address', '1 Rbtest Street'),
    jsonb_build_object('name', 'Ben Rbtest', 'firm', 'RB and Partners', 'areas', jsonb_build_array('Relationship property'), 'property_section', false),
    jsonb_build_object('name', 'M' || U&'\0101' || 'ia O''Rbtest', 'firm', 'Rbvale Law', 'property_section', true, 'email', '', 'phone', null),
    jsonb_build_object('name', 'Sam Rbsame', 'firm', 'Rb & Partners', 'email', 'sam1@example.com'),
    jsonb_build_object('name', 'Sam Rbsame', 'firm', 'Rbvale Law', 'accredited', true),
    jsonb_build_object('name', 'Tess Rbtest'),
    jsonb_build_object('firm', 'Rbvale Law'));
  b := jsonb_build_object('format', 'mre.directory/1', 'list', 'lawyers', 'source', 'nzls', 'gathered_on', d1, 'full', true, 'rows', rows_);
  j := public.agent_directory_refresh(b);
  out := out || 'six lawyers added, the two firms made once each from the same batch, and the row with no name skipped and said: ' || ((j->>'added')::int = 6 and (j->'places'->>'added')::int = 2 and (select count(*) from public.law_firms) = 2
    and jsonb_array_length(j->'skipped') = 1 and j->'skipped'->0->>'why' = 'no name' and (j->'skipped'->0->>'n')::int = 7 and jsonb_array_length(j->'outcomes') = 7 and j->'outcomes'->6->>'outcome' = 'skipped') || '; ';
  select id into la from public.lawyers where name = 'Anna Rbtest'; select id into lb from public.lawyers where name = 'Ben Rbtest';
  select id, firm_id into lc, fb from public.lawyers where name_key = 'maia orbtest'; select firm_id into fa from public.lawyers where id = la;
  out := out || 'each row carries its source, first seen and last seen: ' || (select bool_and(source = 'nzls' and first_seen = d1 and last_seen = d1 and gone_at is null) from public.lawyers) || '; ';
  out := out || 'the firm''s own details are its own, blank where not given: ' || (select phone = '03 999 9000' and address = '1 Rbtest Street' and postal_address = '' from public.law_firms where id = fa) || '; ';
  out := out || 'property lawyers: lists Property, in the section, or accredited; relationship property is not: ' || (select string_agg(name, ',' order by public.directory_fold(name), firm) = 'Anna Rbtest,M' || U&'\0101' || 'ia O''Rbtest,Sam Rbsame' from public.directory_lawyers_read() where property) || '; ';

  -- ── the same batch twice ──
  select md5(string_agg((to_jsonb(l) - 'last_seen')::text, ',' order by l.id)) || md5((select string_agg((to_jsonb(f) - 'last_seen')::text, ',' order by f.id) from public.law_firms f)) into snap from public.lawyers l;
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d2));
  select md5(string_agg((to_jsonb(l) - 'last_seen')::text, ',' order by l.id)) || md5((select string_agg((to_jsonb(f) - 'last_seen')::text, ',' order by f.id) from public.law_firms f)) into snap2 from public.lawyers l;
  out := out || 'the same batch again changes nothing but the last seen date and the run: ' || (snap = snap2 and (j->>'same')::int = 6 and (j->>'added')::int + (j->>'changed')::int + (j->>'gone')::int + (j->>'back')::int = 0 and (j->'places'->>'same')::int = 2
    and (select bool_and(last_seen = d2 and first_seen = d1) from public.lawyers) and (select bool_and(last_seen = d2) from public.law_firms) and (select count(*) from public.directory_runs) = 2) || '; ';
  j := public.agent_directory_refresh(jsonb_set(b, '{gathered_on}', to_jsonb(d2)) || jsonb_build_object('rows', (select jsonb_agg(q.x order by q.o desc) from jsonb_array_elements(rows_) with ordinality q(x, o))));
  select md5(string_agg((to_jsonb(l) - 'last_seen')::text, ',' order by l.id)) into snap2 from public.lawyers l;
  out := out || 'nor does it in another order: ' || (left(snap, 32) = snap2 and (j->>'same')::int = 6) || '; ';

  -- ── what is refused, with nothing changed ──
  select md5((select string_agg(to_jsonb(l)::text, ',' order by l.id) from public.lawyers l) || (select count(*) from public.directory_runs)) into snap;
  n := 0;
  begin perform public.agent_directory_refresh(b); exception when others then if sqlerrm ~ 'before the last one filed' then n := n + 1; end if; end;
  begin perform public.agent_directory_refresh(b || jsonb_build_object('full', false)); exception when others then if sqlerrm ~ 'before the last one filed' then n := n + 1; end if; end;
  out := out || 'an older batch than the last is refused, whole or part: ' || (n = 2) || '; ';
  ok := false; begin perform public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'rows', jsonb_build_array(rows_->0, rows_->1, rows_->2, rows_->3)));
    exception when others then ok := sqlerrm = 'That batch finds only 4 of the 6 lawyers on the list now, under 80 per cent, so it looks half read. Nothing was changed. Read the whole register again, or send allow_fewer if it really is that short.'; end;
  out := out || 'a whole register finding under 80 per cent of those here is refused in plain words: ' || ok || '; ';
  ok := false; begin perform public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'rows', (select jsonb_agg(jsonb_build_object('name', 'Rbother Number' || g)) from generate_series(1, 9) g))); exception when others then ok := sqlerrm ~ 'finds only 0 of the 6'; end;
  out := out || 'so is one with plenty of rows that are other people: ' || ok || '; ';
  n := 0;
  foreach j in array array['null'::jsonb, '[]', b - 'format', b || '{"list":"people"}', b || '{"source":"rea"}', b || '{"full":"yes"}', b - 'full', b || '{"gathered_on":"2026-02-31"}', b || '{"gathered_on":"soon"}',
      b || jsonb_build_object('gathered_on', td + 1), b || '{"rows":{}}', b || '{"rows":[]}', b || jsonb_build_object('gathered_on', td, 'rows', jsonb_build_array('{"firm":"Rb"}'::jsonb)), b || '{"allow_fewer":"yes"}'] loop
    begin perform public.agent_directory_refresh(j); exception when others then if sqlerrm !~ 'null|syntax|cast|operator|column' then n := n + 1; end if; end;
  end loop;
  out := out || 'a wrong shape, list, source, date (a day in the future, a day that isn''t one) or an empty batch is refused in words: ' || (n = 14) || '; ';
  select md5((select string_agg(to_jsonb(l)::text, ',' order by l.id) from public.lawyers l) || (select count(*) from public.directory_runs)) into snap2;
  out := out || 'and nothing refused left a mark: ' || (snap = snap2) || '; ';

  -- ── blanks, and clearing on purpose ──
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'ANNA  RBTEST', 'firm', 'Rb & Partners', 'phone', '', 'email', null, 'areas', '[]'::jsonb, 'address', '  ', 'firm_phone', ''))));
  out := out || 'a blank never wipes what the register gave before, for the lawyer or the firm: ' || (select l.phone = '03 999 9001' and l.email = 'anna@example.com' and l.areas = array['Property', 'Trusts'] and l.address = '1 Rbtest Street' and f.phone = '03 999 9000' and l.name = 'ANNA  RBTEST' is false
      and l.name = 'ANNA RBTEST' from public.lawyers l join public.law_firms f on f.id = l.firm_id where l.id = la) || '; ';
  out := out || 'a part batch marks nobody gone: ' || ((j->>'gone')::int = 0 and (select count(*) from public.lawyers where gone_at is not null) = 0 and (select last_seen = d2 from public.lawyers where id = lb) and (select last_seen = d3 from public.lawyers where id = la)) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Anna Rbtest', 'email', 'new@example.com', 'clear', jsonb_build_array('phone', 'areas', 'email', 'name', 'shoes')))));
  out := out || 'a clear list empties what it names, never a value given in the same row, nor a name: ' || (select phone = '' and areas = '{}' and email = 'new@example.com' and address = '1 Rbtest Street' and firm_id = fa and name = 'Anna Rbtest' from public.lawyers where id = la)
    || '; what it couldn''t clear is said: ' || (jsonb_array_length(j->'notes') = 2 and j->'notes'->0->>'note' = 'can''t clear name') || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Anna Rbtest', 'firm', 'Rb & Partners', 'email', 'not an email', 'phone', repeat('9', 61), 'areas', 'Property', 'accredited', 'yes', 'fax', '1'))));
  out := out || 'a value that can''t be right is left as it was, and said, and the lawyer still counts as seen: ' || ((j->>'same')::int = 1 and jsonb_array_length(j->'notes') = 5 and (select email = 'new@example.com' and not accredited from public.lawyers where id = la)) || '; ';
  perform public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(rows_->0)));

  -- ── matching a lawyer ──
  perform public.agent_directory_correct('lawyer', lb, 'phone', '"03 999 9222"');
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Ben Rbtest', 'firm', 'Rbnew Legal'))));
  out := out || 'a lawyer who changed firm keeps their row, and Tim''s correction with it: ' || ((j->>'changed')::int = 1 and (j->>'added')::int = 0 and (select firm = 'Rbnew Legal' and phone = '03 999 9222' from public.directory_lawyers_read() where id = lb)) || '; ';
  select l.id into x from public.lawyers l where l.name = 'Sam Rbsame' and l.firm_id = fb;
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'sam rbsame', 'firm', 'RBVALE  LAW', 'phone', '03 999 9333'))));
  out := out || 'two who share a name are told apart by their firm: ' || ((j->'outcomes'->0->>'id')::uuid = x and (select count(*) from public.lawyers where name_key = 'sam rbsame') = 2 and (select phone = '' from public.lawyers where name_key = 'sam rbsame' and firm_id = fa)) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Sam Rbsame', 'firm', 'Rbthird Law'))));
  out := out || 'when it can''t tell which of two it is, it adds one and says so: ' || ((j->>'added')::int = 1 and j->'notes'->0->>'note' ~ 'couldn''t tell which' and (select count(*) from public.lawyers where name_key = 'sam rbsame') = 3) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(
    jsonb_build_object('name', 'Pat Rbtwin', 'firm', 'Rb & Partners'), jsonb_build_object('name', 'Pat Rbtwin', 'firm', 'Rb & Partners', 'email', 'pat2@example.com'), jsonb_build_object('name', 'Pat Rbtwin', 'firm', 'Rb & Partners', 'email', 'pat2@example.com'))));
  out := out || 'two rows never land on one record, and the very same row twice is one: ' || ((j->>'added')::int = 2 and j->'skipped'->0->>'why' = 'the same row is in the batch already' and j->'outcomes'->0->'id' <> j->'outcomes'->1->'id') || '; ';
  j2 := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(
    jsonb_build_object('name', 'Pat Rbtwin', 'firm', 'Rb & Partners', 'email', 'pat2@example.com'), jsonb_build_object('name', 'Pat Rbtwin', 'firm', 'Rb & Partners'))));
  out := out || 'and each finds its own again, in either order: ' || ((j2->>'same')::int = 2 and j2->'outcomes'->0->'id' = j->'outcomes'->1->'id' and j2->'outcomes'->1->'id' = j->'outcomes'->0->'id') || '; ';

  j2 := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(
    jsonb_build_object('name', 'Pat Rbtwin', 'firm', 'Rb & Partners', 'phone', '03 999 9401'), jsonb_build_object('name', 'Pat Rbtwin', 'firm', 'Rb & Partners', 'phone', '03 999 9402'))));
  out := out || 'with nothing to tell them apart they still take one record each: ' || ((j2->>'added')::int = 0 and (j2->>'changed')::int = 2 and j2->'outcomes'->0->'id' <> j2->'outcomes'->1->'id') || '; ';

  -- ── gone, and back ──
  select count(*) into n from public.lawyers where gone_at is null;   -- nine: the six, a third Sam and two Pats
  rows_ := (select jsonb_agg(jsonb_build_object('name', l.name, 'firm', l.firm, 'email', l.email)) from public.directory_lawyers_read() l where l.id <> lb);
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d4, 'rows', rows_));
  out := out || 'a whole register marks who it no longer finds as gone, and their firm once nobody is there: ' || (n = 9 and (j->>'gone')::int = 1 and (j->'places'->>'gone')::int = 1 and (select gone_at is not null and last_seen = d3 from public.lawyers where id = lb)
    and (select gone_at is not null from public.law_firms where name = 'Rbnew Legal') and (select count(*) from public.lawyers) = n) || '; ';
  out := out || 'someone gone is kept, left out unless asked for: ' || (not exists (select 1 from public.directory_lawyers_read() where id = lb) and (select count(*) = 1 from public.directory_lawyers_read(true) where id = lb)
    and (public.agent_directory('lawyers', 'ben')->>'total')::int = 0 and (public.agent_directory('lawyers', 'ben', '{"include_gone":true}')->>'total')::int = 1 and (public.agent_directory('lawyers')->'stored'->>'gone')::int = 1) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d4, 'rows', rows_ || jsonb_build_object('name', 'Ben Rbtest')));
  out := out || 'back on the register is the same record again, with its firm and Tim''s correction: ' || ((j->>'back')::int = 1 and (j->>'added')::int = 0 and (j->'places'->>'back')::int = 1 and (select firm = 'Rbnew Legal' and phone = '03 999 9222' and gone_at is null from public.directory_lawyers_read() where id = lb)) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d4, 'allow_fewer', true, 'rows', jsonb_build_array(jsonb_build_object('name', 'Ben Rbtest'), jsonb_build_object('name', 'Anna Rbtest'))));
  out := out || 'allow_fewer lets a short one through: ' || ((j->>'gone')::int = 7 and (j->>'allowed_fewer')::boolean and (select count(*) from public.lawyers where gone_at is null) = 2) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d4, 'full', false, 'rows', rows_));
  out := out || 'and a part batch brings back whoever it finds: ' || ((j->>'back')::int = 7 and (select count(*) from public.lawyers where gone_at is null) = 9) || '; ';

  -- ── Tim's corrections ──
  j := public.agent_directory_correct('lawyer', la, 'email', '" Tim.Rb@example.com "');
  out := out || 'a correction keeps his value, what the register said then, who and when: ' || (j->'v'->>'email' = 'Tim.Rb@example.com' and (select value = '"Tim.Rb@example.com"' and was = '"anna@example.com"' and was_source = 'nzls' and was_seen = d4 and length(set_by) > 0 and set_at = now() and cleared_at is null
    from public.directory_corrections where record_id = la and field = 'email')) || '; ';
  perform public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d4, 'full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Anna Rbtest', 'firm', 'Rb & Partners', 'email', 'later@example.com'))));
  j := public.agent_directory('lawyers', 'anna')->'rows'->0;
  out := out || 'it holds through a refresh, with the register''s new value beside it in its own column: ' || (j->>'email' = 'Tim.Rb@example.com' and j->'corrected'->'email'->>'register' = 'later@example.com' and (j->'corrected'->'email'->>'differs')::boolean and (select email = 'later@example.com' from public.lawyers where id = la)
    and (select was = '"anna@example.com"' from public.directory_corrections where record_id = la and field = 'email' and cleared_at is null)) || '; ';
  perform public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d4, 'full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Anna Rbtest', 'firm', 'Rb & Partners', 'email', 'tim.rb@EXAMPLE.com'))));
  j := public.agent_directory('lawyers', 'anna')->'rows'->0;
  out := out || 'once the register says the same the correction stays and is no longer a difference: ' || (j->'corrected' ? 'email' and not (j->'corrected'->'email'->>'differs')::boolean) || '; ';
  perform public.agent_directory_correct('lawyer', la, 'email', '"tim2@example.com"');
  out := out || 'one open correction a field, the earlier one kept as cleared: ' || (select count(*) = 2 and count(*) filter (where cleared_at is null) = 1 and bool_and(cleared_at is null or cleared_by is not null) from public.directory_corrections where record_id = la and field = 'email') || '; ';
  perform public.agent_directory_correct('lawyer', la, 'phone', null);
  out := out || 'he may say there is none: ' || (select l.phone = '' and l.corrected->'phone'->>'register' = '03 999 9001' from public.directory_lawyers_read() l where l.id = la) || '; ';
  j := public.agent_directory_uncorrect('lawyer', la, 'phone');
  out := out || 'the register''s value comes back when he takes it off, the correction kept: ' || (j->'v'->>'phone' = '03 999 9001' and not j->'c' ? 'phone' and (select count(*) = 1 and bool_and(cleared_at is not null) from public.directory_corrections where record_id = la and field = 'phone')) || '; ';
  ok := false; begin perform public.agent_directory_uncorrect('lawyer', la, 'phone'); exception when others then ok := sqlerrm = 'There is no correction there to take off'; end;
  perform public.agent_directory_correct('lawyer', la, 'address', '"1 Rbtest Street"');
  out := out || 'nothing to take off is said, and typing what the register says makes no correction: ' || (ok and not exists (select 1 from public.directory_corrections where record_id = la and field = 'address')) || '; ';
  perform public.agent_directory_correct('firm', fa, 'name', '"Rb Partners Rbgroup"'); perform public.agent_directory_correct('firm', fa, 'phone', '"0800 999 999"');
  select count(*) into n from public.lawyers where firm_id = fa and gone_at is null;
  out := out || 'a firm is corrected once and shows for all its people: ' || (n > 1 and (select count(*) = n and bool_and(firm_phone = '0800 999 999' and firm_corrected->'name'->>'register' = 'Rb & Partners') from public.directory_lawyers_read() where firm = 'Rb Partners Rbgroup')
    and (public.agent_directory('lawyers', 'rbgroup')->>'total')::int = n and (public.agent_directory('lawyers', 'rbgroup')->'rows'->0->>'firm_people')::int = n) || '; ';
  perform public.agent_directory_correct('lawyer', lb, 'name', '"Benjamin Rbtest"');
  select count(*) into n from public.lawyers;
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d4, 'full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Benjamin Rbtest', 'firm', 'Rbnew Legal'), jsonb_build_object('name', 'Anna Rbtest', 'firm', 'RB PARTNERS RBGROUP'))));
  out := out || 'when the register catches up with a name he corrected, a person''s or a firm''s, it is the same record: ' || ((j->>'added')::int = 0 and (j->'places'->>'added')::int = 0 and (select count(*) from public.lawyers) = n and (select name = 'Benjamin Rbtest' and gone_at is null from public.lawyers where id = lb)
    and (select l.firm_id = fa from public.lawyers l where l.id = la) and not (select (corrected->'name'->>'differs')::boolean from public.directory_lawyers_read() where id = lb) and (select f.name = 'RB PARTNERS RBGROUP' from public.law_firms f where f.id = fa)) || '; ';
  perform public.agent_directory_correct('lawyer', lb, 'property_section', 'true'); perform public.agent_directory_correct('lawyer', lb, 'areas', '["Wills", " wills ", "", "Commercial property"]');
  out := out || 'yes or no and the areas can be corrected too: ' || (select property_section and property and areas = array['Commercial property', 'Wills'] from public.directory_lawyers_read() where id = lb) || '; ';
  n := 0;
  for r in select * from (values ('lawyer', la, 'email', '"nope"'::jsonb, 'doesn''t look like an email'), ('lawyer', la, 'email', '"a b@example.com"', 'doesn''t look like an email'), ('lawyer', la, 'phone', '"ring me"', 'doesn''t look like a phone'), ('lawyer', la, 'phone', to_jsonb(repeat('1', 61)), 'too long'),
      ('lawyer', la, 'name', '"  "', 'left blank'), ('lawyer', la, 'name', to_jsonb(repeat('a', 201)), 'too long'), ('lawyer', la, 'address', to_jsonb(repeat('a', 301)), 'too long'), ('lawyer', la, 'accredited', '"yes"', 'yes or no'), ('lawyer', la, 'areas', '"Property"', 'a list'),
      ('lawyer', la, 'firm_id', '"x"', 'can''t be corrected'), ('lawyer', la, 'phone', '[1]', 'must be words'), ('lawyer', la, null, '"x"', 'can''t be corrected'), ('firm', la, 'name', '"x"', 'isn''t in the directory'), ('agents', la, 'name', '"x"', 'Say what'), ('firm', fa, 'email', '"a@example.com"', 'can''t be corrected')) z(k, i, f, v, w) loop
    begin perform public.agent_directory_correct(r.k, r.i, r.f, r.v); exception when others then if position(r.w in sqlerrm) > 0 then n := n + 1; end if; end;
  end loop;
  out := out || 'a wrong or too long value, field or record is refused in words: ' || (n = 15) || '; ';

  -- ── the reader ──
  out := out || 'search: any part of a name or firm, words in any order, macrons, case and apostrophes ignored: ' || ((public.agent_directory('lawyers', 'orb MAIA')->'rows'->0->>'id')::uuid = lc and (public.agent_directory('lawyers', 'rbvale m' || U&'\0101' || 'ia')->>'total')::int = 1
    and (public.agent_directory('lawyers', 'O' || U&'\2019' || 'Rb')->>'total')::int = 1 and (public.agent_directory('lawyers', 'nobody rb')->>'total')::int = 0 and (public.agent_directory('lawyers', '%')->>'total')::int = 0) || '; ';
  j := public.agent_directory('lawyers', '', '{"limit":2,"offset":1}'); j2 := public.agent_directory('lawyers', '', '{"limit":100000}');
  out := out || 'a page at a time, in name order, with the total and the last refresh: ' || (jsonb_array_length(j->'rows') = 2 and (j->>'total')::int = 9 and j->'rows'->0 = j2->'rows'->1 and j->'rows'->1 = j2->'rows'->2 and (j2->>'limit')::int = 200 and j->'last'->>'gathered_on' = d4::text and j->'last'->>'source' = 'nzls'
    and (select string_agg(q.x->>'name', '|' order by q.o) = string_agg(q.x->>'name', '|' order by public.directory_fold(q.x->>'name'), q.o) from jsonb_array_elements(j2->'rows') with ordinality q(x, o))) || '; ';
  out := out || 'property lawyers only: ' || (select (public.agent_directory('lawyers', '', '{"property_only":true}')->>'total')::int = count(*) and count(*) between 1 and 8 from public.directory_lawyers_read() where property) || '; ';
  out := out || 'a wrong option is taken as none: ' || (jsonb_array_length(public.agent_directory('lawyers', '', '{"limit":"many","offset":-3,"property_only":"yes"}')->'rows') = 9 and jsonb_array_length(public.agent_directory('lawyers', null, null)->'rows') = 9) || '; ';

  -- ── the agents ──
  rows_ := jsonb_build_array(
    jsonb_build_object('name', 'Ada Rbagent', 'agency', 'Rb Realty', 'office', 'Rbhill', 'company', 'Rbgroup Realty Limited', 'licence_number', '99900001'),
    jsonb_build_object('name', 'Bo Rbagent', 'agency', 'Rb Realty', 'office', 'Rbvale', 'company', 'Rbgroup Realty Limited', 'licence_number', 99900002),
    jsonb_build_object('name', 'Cy Rbagent', 'agency', 'Rbother Homes', 'office', 'Rbhill', 'company', 'Rbgroup Realty Limited'),
    jsonb_build_object('name', 'Di Rbagent', 'agency', 'McGuire Real Estate', 'office', 'Dunedin', 'company', 'MCGUIRE REAL ESTATE LIMITED', 'licence_number', '99900004'),
    jsonb_build_object('name', 'Ed Rbagent', 'company', 'Rbalone Limited'));
  b := jsonb_build_object('format', 'mre.directory/1', 'list', 'agents', 'source', 'rea', 'gathered_on', d1, 'full', true, 'rows', rows_);
  j := public.agent_directory_refresh(b); j2 := public.agent_directory_refresh(b);
  out := out || 'the agents have their own dates and their own list; agency and office together are one office: ' || ((j->>'added')::int = 5 and (j->'places'->>'added')::int = 5 and (j2->>'same')::int = 5 and (j2->'places'->>'same')::int = 5
    and (select count(*) = 2 from public.agencies where agency = 'Rb Realty') and (select count(distinct agency) = 2 from public.agencies where company = 'Rbgroup Realty Limited') and (public.agent_directory('lawyers')->>'total')::int = 9) || '; ';
  out := out || 'an office with only its company named goes by the company: ' || exists (select 1 from public.agencies where agency = 'Rbalone Limited' and company = 'Rbalone Limited') || '; ';
  out := out || 'McGuire Real Estate Limited is Tim''s own, by the licensed company, and nobody else''s is: ' || (select string_agg(name, ',') = 'Di Rbagent' from public.directory_licensees_read() where own) || '; ';
  select p.id, p.agency_id into pa, ag from public.licensees p where p.name = 'Ada Rbagent'; select id into pb from public.licensees where name = 'Cy Rbagent';
  j := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Ada Jane Rbagent', 'agency', 'Rbother Homes', 'office', 'Rbhill', 'licence_number', '999 000 01'))));
  out := out || 'the licence number finds them when the name fits, at another agency, with a middle name: ' || ((j->'outcomes'->0->>'id')::uuid = pa and (j->>'changed')::int = 1) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Zoe Rbelse', 'agency', 'Rb Realty', 'office', 'Rbhill', 'licence_number', '99900001'))));
  out := out || 'a licence number under another name is someone else, and said: ' || ((j->>'added')::int = 1 and j->'notes'->0->>'note' ~ 'under another name' and (select name = 'Ada Jane Rbagent' from public.licensees where id = pa)) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'CY RBAGENT', 'agency', 'rbother homes', 'office', 'rbhill', 'licence_number', '99900003'))));
  out := out || 'with no licence number held, the name and agency find them: ' || ((j->'outcomes'->0->>'id')::uuid = pb and (select licence_number = '99900003' from public.licensees where id = pb)) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Ed Rbagent', 'agency', 'Rb Realty', 'office', 'Rbvale'))));
  out := out || 'else the one current person with that name: ' || ((j->>'added')::int = 0 and (j->>'changed')::int = 1 and (select agency = 'Rb Realty' and office = 'Rbvale' from public.directory_licensees_read() where name = 'Ed Rbagent')) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Cy Rbagent', 'agency', 'Rb Realty', 'office', 'Rbvale', 'licence_number', '99900099'))));
  out := out || 'but not one whose licence number is another: that is someone else, and said: ' || ((j->>'added')::int = 1 and j->'notes'->0->>'note' ~ 'another licence number' and (select licence_number = '99900003' from public.licensees where id = pb)) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Cy Rbagent', 'agency', 'Rbfar Homes', 'office', 'Rbhill'))));
  out := out || 'two with that name and no way to tell: added, and said: ' || ((j->>'added')::int = 1 and j->'notes'->0->>'note' ~ 'couldn''t tell which') || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Bo Rbagent', 'agency', 'Rb Realty', 'licence_number', ''))));
  out := out || 'an office left blank leaves them where they were, and makes no office: ' || ((j->>'same')::int = 1 and (j->'places'->>'added')::int = 0 and (select office = 'Rbvale' and licence_number = '99900002' from public.directory_licensees_read() where name = 'Bo Rbagent')) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Gil Rbagent', 'agency', 'Rbsame Homes', 'office', 'Rbhill', 'licence_number', '99900011'), jsonb_build_object('name', 'Gil Rbagent', 'agency', 'Rbsame Homes', 'office', 'Rbhill', 'licence_number', '99900012'))));
  j2 := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Gil Rbagent', 'agency', 'Rbsame Homes', 'office', 'Rbhill', 'licence_number', '99900012'), jsonb_build_object('name', 'Gil Rbagent', 'agency', 'Rbsame Homes', 'office', 'Rbhill', 'licence_number', '99900011'))));
  out := out || 'two of one name at one office stay two, each by their licence number: ' || ((j->>'added')::int = 2 and (j2->>'same')::int = 2 and j2->'outcomes'->0->'id' = j->'outcomes'->1->'id') || '; ';
  perform public.agent_directory_correct('agency', ag, 'office', '"Rbhill Central"'); perform public.agent_directory_correct('agency', ag, 'company', '"McGuire Real Estate Ltd"');
  out := out || 'an agency is corrected once for all its people, and his company makes it his own: ' || (select count(*) = 1 and bool_and(office = 'Rbhill Central' and own and agency_corrected->'office'->>'register' = 'Rbhill') from public.directory_licensees_read() where agency_id = ag) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Zoe Rbelse', 'agency', 'Rb Realty', 'office', 'Rbhill Central', 'licence_number', '99900001'))));
  out := out || 'and the register catching up with it is the same office: ' || ((j->'places'->>'added')::int = 0 and (select office = 'Rbhill Central' from public.agencies where id = ag)) || '; ';
  out := out || 'agents are found by name, agency or office: ' || ((public.agent_directory('agents', 'central zoe')->>'total')::int = 1 and (public.agent_directory('agents', 'rbsame')->>'total')::int = 2 and (public.agent_directory('agents', 'dunedin mcguire')->'rows'->0->>'own')::boolean) || '; ';
  ok := false; begin perform public.agent_directory_refresh(b || jsonb_build_object('gathered_on', td, 'rows', jsonb_build_array(rows_->0, rows_->1))); exception when others then ok := sqlerrm ~ 'finds only 2 of the 10 agents'; end;
  out := out || 'half a register of agents is refused too: ' || ok || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', td, 'allow_fewer', true, 'rows', rows_));
  out := out || 'and a whole one marks the gone, their offices with them, nothing deleted: ' || ((j->>'gone')::int = (select count(*) from public.licensees where gone_at is not null) and (select count(*) from public.licensees where gone_at is null) = 5 and (select count(*) from public.licensees) = 10
    and (select bool_and((g.gone_at is null) = exists (select 1 from public.licensees p where p.agency_id = g.id and p.gone_at is null)) from public.agencies g)) || '; ';
  select bool_and(p.prosrc !~* '\m(delete\s+from|truncate)\M') into ok from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^(agent_)?directory(_|$)';
  out := out || 'no function deletes anything: ' || ok || '; ';

  -- ── one name, two people: the email goes with the person ──
  b := jsonb_build_object('format', 'mre.directory/1', 'list', 'lawyers', 'source', 'nzls', 'gathered_on', td, 'full', true, 'allow_fewer', true);
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Sam Rb","firm":"RbA","email":"one@example.com"},{"name":"Sam Rb","firm":"RbB","email":"two@example.com"}]}');
  la := (j->'outcomes'->0->>'id')::uuid; lb := (j->'outcomes'->1->>'id')::uuid;
  perform public.agent_directory_correct('lawyer', la, 'phone', '"03 999 9001"'); perform public.agent_directory_correct('lawyer', lb, 'phone', '"03 999 9002"');
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Sam Rb","firm":"RbA","email":"TWO@example.com"}]}');
  out := out || 'the first Sam retired and the second moved to that firm: the second keeps their record and Tim''s correction, the first is gone: ' || ((j->'outcomes'->0->>'id')::uuid = lb and (j->>'added')::int = 0 and (select gone_at is not null and email = 'one@example.com' from public.lawyers where id = la)
    and (select count(*) = 1 and bool_and(id = lb and phone = '03 999 9002' and firm = 'RbA') from public.directory_lawyers_read() where name = 'Sam Rb')) || '; ';
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Sam Rb","firm":"RbA","email":"one@example.com"},{"name":"Sam Rb","firm":"RbB","email":"two@example.com"}]}');
  ok := (j->'outcomes'->0->>'id')::uuid = la and (j->'outcomes'->1->>'id')::uuid = lb;
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Sam Rb","firm":"RbA","email":"two@example.com"},{"name":"Sam Rb","firm":"RbB","email":"one@example.com"}]}');
  out := out || 'the two swap firms, keeping their emails: each keeps their own record: ' || (ok and (j->'outcomes'->0->>'id')::uuid = lb and (j->'outcomes'->1->>'id')::uuid = la and (j->>'added')::int = 0 and (select phone = '03 999 9001' and firm = 'RbB' from public.directory_lawyers_read() where id = la)) || '; ';
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Sam Jo Rb","firm":"RbC","email":"one@example.com"},{"name":"Sam Rb","firm":"RbB","email":"two@example.com"}]}');
  out := out || 'a middle name gained and a new firm at once, by the email: ' || ((j->'outcomes'->0->>'id')::uuid = la and (j->'outcomes'->1->>'id')::uuid = lb and (j->>'added')::int = 0 and (select name = 'Sam Jo Rb' from public.lawyers where id = la)) || '; ';
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Sam Rb","firm":"RbB","email":"one@example.com"},{"name":"Sam Rb","firm":"RbA","email":"two@example.com"}]}');
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Sam Rb","firm":"RbB","email":"three@example.com"},{"name":"Sam Rb","firm":"RbA","email":"two@example.com"}]}');
  out := out || 'a new email at a firm where one of two Sams was: never handed that record: added, and said: ' || ((j->>'added')::int = 1 and (j->'outcomes'->0->>'id')::uuid not in (la, lb) and (j->'outcomes'->1->>'id')::uuid = lb and (select gone_at is not null and email = 'one@example.com' from public.lawyers where id = la)
    and jsonb_array_length(j->'notes') = 1 and j->'notes'->0->>'note' ~ 'this email is new here, so it couldn''t tell which: added') || '; ';
  x := (j->'outcomes'->0->>'id')::uuid; j := public.agent_directory_refresh(b || '{"rows":[{"name":"Sam Rb","firm":"RbA","email":"two@example.com"},{"name":"Sam Rb","firm":"RbB","email":"three@example.com"}]}');
  out := out || 'and the next time the same two are the same: ' || ((j->>'same')::int = 2 and (j->'outcomes'->1->>'id')::uuid = x and jsonb_array_length(j->'notes') = 0) || '; ';
  perform public.agent_directory_correct('lawyer', x, 'email', '"four@example.com"');
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Sam Rb","firm":"RbA","email":"four@example.com"},{"name":"Sam Rb","firm":"RbB","email":"two@example.com"}]}');
  out := out || 'the email Tim corrected theirs to is theirs too: ' || ((j->'outcomes'->0->>'id')::uuid = x and (j->'outcomes'->1->>'id')::uuid = lb and (j->>'added')::int = 0) || '; ';
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Lone Rb","firm":"RbA","email":"lone@example.com"}]}'); x := (j->'outcomes'->0->>'id')::uuid;
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Lone Rb","firm":"RbA","email":"lone2@example.com"}]}');
  out := out || 'the only one of a name, at the same firm with a new email, is the same person: ' || ((j->'outcomes'->0->>'id')::uuid = x and (j->>'changed')::int = 1) || '; ';
  -- a lawyer off the register, then someone of that name with another email: never handed the old record, at any firm
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Una Rb","firm":"RbA","email":"una@example.com"},{"name":"Vic Rb","firm":"RbA","email":"vic@example.com"},{"name":"Wes Rb","firm":"RbA"},{"name":"Lone Rb","firm":"RbA","email":"lone2@example.com"}]}');
  la := (j->'outcomes'->0->>'id')::uuid; lb := (j->'outcomes'->1->>'id')::uuid; lc := (j->'outcomes'->2->>'id')::uuid; perform public.agent_directory_correct('lawyer', la, 'phone', '"03 999 9051"'); perform public.agent_directory_correct('lawyer', lb, 'email', '"vic.rb@example.com"');
  perform public.agent_directory_refresh(b || '{"rows":[{"name":"Lone Rb","firm":"RbA","email":"lone2@example.com"}]}');
  j2 := b || '{"rows":[{"name":"Una Rb","firm":"RbB","email":"una.new@example.com"},{"name":"Vic Rb","firm":"RbB","email":"vic.rb@example.com"},{"name":"Wes Rb","firm":"RbB","email":"wes@example.com"},{"name":"Lone Rb","firm":"RbB","email":"lone3@example.com"}]}';
  j := public.agent_directory_refresh(j2); x := (j->'outcomes'->0->>'id')::uuid;
  out := out || 'someone new with the name of a lawyer off the register, and another email, is added, and said; Tim''s correction stays with the old record: ' || (x <> la and (j->>'added')::int = 2 and (select gone_at is not null and email = 'una@example.com' from public.lawyers where id = la)
    and (select phone = '' from public.directory_lawyers_read() where id = x) and (select phone = '03 999 9051' from public.directory_lawyers_read(true) where id = la) and jsonb_array_length(j->'notes') = 2 and (j->'notes'->0->>'n')::int = 1 and (j->'notes'->1->>'n')::int = 3 and j->'notes'->1->'note' = j->'notes'->0->'note' and j->'notes'->0->>'note' = 'someone with this name was here before at another firm or with another email and is off the register, so it couldn''t tell if it is them: added') || '; ';
  out := out || 'but the same person comes back when the email is one Tim corrected theirs to, one who never had an email does not at another firm, and one still current with a new email is the same: ' || ((j->'outcomes'->1->>'id')::uuid = lb and (j->'outcomes'->2->>'id')::uuid <> lc and (j->>'back')::int = 1 and (j->>'changed')::int = 1) || '; ';
  j := public.agent_directory_refresh(j2); out := out || 'and the same again changes nobody: ' || ((j->>'same')::int = 4) || '; ';
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Kit Rb","firm":"RbA","email":"front@example.com"},{"name":"Kit Rb","firm":"RbB","email":"front@example.com"},{"name":"Lee Rb","firm":"RbA","email":"front@example.com"}]}');
  j2 := public.agent_directory_refresh(b || '{"rows":[{"name":"Lee Rb","firm":"RbB","email":"front@example.com"},{"name":"Kit Rb","firm":"RbB","email":"front@example.com"},{"name":"Kit Rb","firm":"RbA","email":"front@example.com"}]}');
  ok := (j2->>'same')::int + (j2->>'changed')::int = 3;
  b := b || '{"full":false}'; j := j || jsonb_build_object('late', public.agent_directory_refresh(b || '{"rows":[{"name":"Lee May Rb","firm":"RbA","email":"front@example.com"},{"name":"Kit Rb","firm":"RbB","email":"front@example.com"}]}')); b := b || '{"full":true}';
  out := out || 'an email several share tells nobody apart, and gives nobody a record under a longer name: ' || (ok and j->'late'->'outcomes'->0->>'outcome' = 'added' and j2->'outcomes'->0->'id' = j->'outcomes'->2->'id' and j2->'outcomes'->1->'id' = j->'outcomes'->1->'id' and j2->'outcomes'->2->'id' = j->'outcomes'->0->'id') || '; ';
  -- people nothing tells apart (one with no firm given), the very same batch sent again: each row finds the record it was filed to
  perform public.agent_directory_refresh(b || '{"rows":[{"name":"Pim Rb","firm":"RbC"},{"name":"Pim Rb","firm":"RbC","address":"1 Rbtest Street"}]}');
  j := b || '{"rows":[{"name":"Pim Rb","firm":"RbC","address":"1 Rbtest Street"},{"name":"Pim Rb","phone":"03 999 9041","address":"1 Rbtest Street"}]}';
  j2 := public.agent_directory_refresh(j); j := public.agent_directory_refresh(j);
  out := out || 'people nothing tells apart, in the very same batch sent again: each row finds its own: ' || ((j->>'same')::int = 2 and (select bool_and(j2->'outcomes'->g->'id' = j->'outcomes'->g->'id') from generate_series(0, 1) g) and not j ?| array['batch_ids', 'batch_key', 'seq']) || '; ';
  -- the email, then the phone, still tell two at one firm apart when the email is at two firms and something else changed as well
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Mo Rb","firm":"RbA"},{"name":"Mo Rb","firm":"RbA","email":"mo@example.com"},{"name":"Mo Rb","firm":"RbB","email":"mo@example.com"}]}');
  j2 := public.agent_directory_refresh(b || '{"rows":[{"name":"Mo Rb","firm":"RbA","email":"mo@example.com","address":"2 Rbtest Street"},{"name":"Mo Rb","firm":"RbA","address":"3 Rbtest Street"},{"name":"Mo Rb","firm":"RbB","email":"mo@example.com"}]}');
  out := out || 'at one firm the email tells two of a name apart: ' || (j2->'outcomes'->0->'id' = j->'outcomes'->1->'id' and j2->'outcomes'->1->'id' = j->'outcomes'->0->'id' and (j2->>'added')::int = 0) || '; ';
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Ned Rb","firm":"RbA","phone":"03 999 9011"},{"name":"Ned Rb","firm":"RbA","phone":"03 999 9012"}]}');
  j2 := public.agent_directory_refresh(b || '{"rows":[{"name":"Ned Rb","firm":"RbA","phone":"(03) 999 9012","address":"2 Rbtest Street"},{"name":"Ned Rb","firm":"RbA","phone":"(03) 999 9011","address":"3 Rbtest Street"}]}');
  out := out || 'and so does the phone: ' || (j2->'outcomes'->0->'id' = j->'outcomes'->1->'id' and j2->'outcomes'->1->'id' = j->'outcomes'->0->'id' and (j2->>'added')::int = 0) || '; ';

  -- ── Tim's own people, and the day in the heading ──
  j := public.agent_directory_refresh(b || '{"source":"tim","full":false,"allow_fewer":false,"rows":[{"name":"Oz Rbown","firm":"Rbown Law","phone":"03 999 9021"},{"name":"Ned Rb","firm":"RbA","phone":"03 999 9012","email":"ned@example.com"}]}');
  x := (j->'outcomes'->0->>'id')::uuid; lc := (j->'outcomes'->1->>'id')::uuid;
  out := out || 'someone Tim adds is his; one the register has stays the register''s: ' || ((select source = 'tim' from public.lawyers where id = x) and (select source = 'nzls' and email = 'ned@example.com' from public.lawyers where id = lc)) || '; ';
  out := out || 'the heading''s run is the last whole register, not the part list after it: ' || ((select d.is_full and d.source = 'nzls' from public.directory_runs d where d.id = (public.agent_directory('lawyers')->'last'->>'id')::uuid)
    and (public.agent_directory('agents')->'last'->>'is_full')::boolean) || '; ';
  j := public.agent_directory_refresh(b || '{"allow_fewer":false,"rows":[{"name":"Ned Rb","firm":"RbA","phone":"03 999 9011"},{"name":"Ned Rb","firm":"RbA","phone":"03 999 9012"}]}');
  out := out || 'a whole register that doesn''t list him leaves him be, and he isn''t counted as missing: ' || ((j->>'gone')::int = 0 and (select gone_at is null and source = 'tim' from public.lawyers where id = x)) || '; ';
  select updated_at into t0 from public.lawyers where id = x;
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Oz Rbown","firm":"Rbown Law","phone":"03 999 9021"},{"name":"Ned Rb","firm":"RbA","phone":"03 999 9011"},{"name":"Ned Rb","firm":"RbA","phone":"03 999 9012"}]}');
  out := out || 'once the register lists him, just as he was, he is the register''s, and his firm: ' || ((j->>'same')::int = 3 and (select l.source = 'nzls' and f.source = 'nzls' from public.lawyers l join public.law_firms f on f.id = l.firm_id where l.id = x)) || '; ';
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Ned Rb","firm":"RbA","phone":"03 999 9011"},{"name":"Ned Rb","firm":"RbA","phone":"03 999 9012"}]}');
  ok := (j->>'gone')::int = 1 and (select gone_at is not null from public.lawyers where id = x);
  j := public.agent_directory_refresh(b || '{"source":"tim","full":false,"rows":[{"name":"Oz Rbown"}]}');
  out := out || 'and can go off it like anyone; brought back by Tim he is Tim''s again: ' || (ok and (j->>'back')::int = 1 and (select source = 'tim' and gone_at is null from public.lawyers where id = x)) || '; ';

  -- ── offices: a corrected one, and two companies for one ──
  b := jsonb_build_object('format', 'mre.directory/1', 'list', 'agents', 'source', 'rea', 'gathered_on', td, 'full', true, 'allow_fewer', true);
  perform public.agent_directory_refresh(b || '{"source":"tim","full":false,"rows":[{"name":"Una Rbown","agency":"Rbown Realty","office":"Rbhill"}]}');
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Jo Rbjo","agency":"Rb","office":"Hill"},{"name":"K Rbk","agency":"Rc","office":"Hill"}]}');
  pa := (j->'outcomes'->0->>'id')::uuid; pb := (j->'outcomes'->1->>'id')::uuid; select p.agency_id into ag from public.licensees p where p.id = pa; select p.agency_id into fa from public.licensees p where p.id = pb;
  ok := (select gone_at is null and source = 'tim' from public.licensees where name = 'Una Rbown');
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Jo Rbjo","agency":"Rb","office":"Hill"},{"name":"K Rbk","agency":"Rc","office":"Hill"},{"name":"Una Rbown","agency":"Rbown Realty","office":"Rbhill"}]}');
  out := out || 'an agent Tim adds is his until the register lists them: ' || (ok and (j->>'same')::int = 3 and (select p.source = 'rea' and a.source = 'rea' from public.licensees p join public.agencies a on a.id = p.agency_id where p.name = 'Una Rbown')) || '; ';
  perform public.agent_directory_correct('agency', ag, 'agency', '"Rc"'); perform public.agent_directory_correct('agency', ag, 'office', '""');
  begin j := public.agent_directory_refresh(b || '{"rows":[{"name":"Jo Rbjo","agency":"Rc"},{"name":"K Rbk","agency":"Rc","office":"Hill"}]}'); e := ''; exception when others then e := sqlerrm; j := '{}'; end;
  out := out || 'an office Tim corrected to one that is there already is never made into it: Jo, sent as Rc with no office, stays where he is, and the office keeps the register''s own name: ' || (e = '' and coalesce((j->'outcomes'->0->>'id')::uuid = pa and (j->'outcomes'->1->>'id')::uuid = pb, false)
    and (select agency_id = ag from public.licensees where id = pa) and (select agency_id = fa from public.licensees where id = pb) and (select agency = 'Rb' and office = 'Hill' and gone_at is null from public.agencies where id = ag)) || '; ';
  -- the same, when the office it would become isn't in the batch
  j := public.agent_directory_refresh(b || '{"full":false,"rows":[{"name":"Jo Rbjo","agency":"Rf","office":"Hill"}]}'); select p.agency_id into ag from public.licensees p where p.id = pa;
  perform public.agent_directory_correct('agency', ag, 'agency', '"Rc"'); perform public.agent_directory_correct('agency', ag, 'office', '""');
  begin j := public.agent_directory_refresh(b || '{"full":false,"rows":[{"name":"Jo Rbjo","agency":"Rc"}]}'); e := ''; exception when others then e := sqlerrm; end;
  out := out || 'nor when only Jo is in the batch: ' || (e = '' and (select agency_id = ag from public.licensees where id = pa) and (select agency = 'Rf' and office = 'Hill' from public.agencies where id = ag)) || '; ';
  -- the same, with the other office new in the very same batch
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Jo Rbjo","agency":"Rd","office":"Hill"}]}'); select p.agency_id into ag from public.licensees p where p.id = pa;
  perform public.agent_directory_correct('agency', ag, 'agency', '"Re"'); perform public.agent_directory_correct('agency', ag, 'office', '""');
  begin j := public.agent_directory_refresh(b || '{"rows":[{"name":"Jo Rbjo","agency":"Re"},{"name":"K Rbk","agency":"Re","office":"Hill"}]}'); e := ''; exception when others then e := sqlerrm; j := '{}'; end;
  j2 := public.agent_directory_refresh(b || '{"rows":[{"name":"K Rbk","agency":"Re","office":"Hill"},{"name":"Jo Rbjo","agency":"Re"}]}');
  out := out || 'nor into one new in the same batch; and again, the other way round, nothing moves: ' || (e = '' and (j2->>'same')::int = 2 and (j2->'places'->>'added')::int + (j2->'places'->>'changed')::int = 0) || '; ';
  -- an office's agency and office names come only from the rows that name it, never from a row with no office
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Ann Rbn","agency":"Rb Realty","office":"Vale"},{"name":"Bea Rbn","agency":"Rb Realty","office":"Vale"},{"name":"Cy Rbn","agency":"Rb Realty","office":"Hill"}]}');
  pa := (j->'outcomes'->0->>'id')::uuid; pb := (j->'outcomes'->1->>'id')::uuid; x := (j->'outcomes'->2->>'id')::uuid; select p.agency_id into ag from public.licensees p where p.id = pa; select p.agency_id into fa from public.licensees p where p.id = x;
  perform public.agent_directory_correct('agency', ag, 'agency', '"Rb Homes"'); perform public.agent_directory_correct('agency', ag, 'office', '"Hill"');
  rows_ := '[{"name":"Ann Rbn","agency":"Rb Realty","company":"Rbco Limited"},{"name":"Bea Rbn","agency":"Rb Homes","office":"Hill"},{"name":"Cy Rbn","agency":"Rb Realty","office":"Hill"}]';
  begin j := public.agent_directory_refresh(b || jsonb_build_object('rows', rows_)); e := ''; exception when others then e := sqlerrm; j := '{}'; end;
  out := out || 'agency and office corrected together, and a row with no office: each office keeps its own name, and the row counts for the company only: ' || (e = '' and (select agency_id = ag from public.licensees where id = pa) and (select agency_id = ag from public.licensees where id = pb) and (select agency_id = fa from public.licensees where id = x)
    and (select agency = 'Rb Homes' and office = 'Hill' and company = 'Rbco Limited' from public.agencies where id = ag) and (select agency = 'Rb Realty' and office = 'Hill' and company = '' from public.agencies where id = fa)) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('rows', jsonb_build_array(rows_->2, rows_->0, rows_->1)));
  out := out || 'and again, in another order, nobody and no office moves: ' || ((j->>'same')::int = 3 and (j->'places'->>'same')::int = 2 and (j->'places'->>'gone')::int + (j->'places'->>'added')::int = 0) || '; ';
  -- someone with no office given stays where they are while the office is that agency's by either name, whatever the order of the rows
  ok := true;
  for n in 0..1 loop
    j := public.agent_directory_refresh(b || jsonb_build_object('rows', jsonb_build_array(jsonb_build_object('name', 'Ann Rbn' || n, 'agency', 'Rbs Realty' || n, 'office', 'Vale'), jsonb_build_object('name', 'Bea Rbn' || n, 'agency', 'Rbs Realty' || n, 'office', 'Vale'))));
    pa := (j->'outcomes'->0->>'id')::uuid; select p.agency_id into ag from public.licensees p where p.id = pa; perform public.agent_directory_correct('agency', ag, 'agency', to_jsonb('Rbs Homes' || n));
    rows_ := jsonb_build_array(jsonb_build_object('name', 'Bea Rbn' || n, 'agency', 'Rbs Homes' || n, 'office', 'Vale'), jsonb_build_object('name', 'Ann Rbn' || n, 'agency', 'Rbs Realty' || n));
    j := public.agent_directory_refresh(b || jsonb_build_object('rows', case n when 0 then rows_ else jsonb_build_array(rows_->1, rows_->0) end));
    ok := ok and (j->>'added')::int = 0 and (j->'places'->>'added')::int = 0 and (select agency_id = ag from public.licensees where id = pa) and (select agency = 'Rbs Homes' || n from public.agencies where id = ag);
    foreach j2 in array array[rows_, rows_, jsonb_build_array(rows_->1, rows_->0)] loop
      j := public.agent_directory_refresh(b || jsonb_build_object('rows', j2)); ok := ok and (j->>'same')::int = 2 and (j->'places'->>'same')::int = 1 and (j->'places'->>'added')::int + (j->'places'->>'gone')::int = 0 and (select agency_id = ag from public.licensees where id = pa);
    end loop;
  end loop;
  out := out || 'a row with no office leaves them at the office now under Tim''s name for it, in either order, and the same batch again moves nobody: ' || ok || '; ';
  -- someone new with no office: that agency's one office, by either name; with two, an office with no name; never one just renamed away from it
  j := public.agent_directory_refresh(b || '{"full":false,"rows":[{"name":"Deb Rbn","agency":"Rbs Homes1"},{"name":"Eli Rbn","agency":"Rbnone"},{"name":"Fay Rbn","agency":"RBNONE"}]}');
  ok := (j->>'added')::int = 3 and (j->'places'->>'added')::int = 1 and (select agency_id = ag from public.licensees where name = 'Deb Rbn') and (select count(distinct agency_id) = 1 from public.licensees where name in ('Eli Rbn', 'Fay Rbn'));
  j := public.agent_directory_refresh(b || '{"full":false,"rows":[{"name":"Gus Rbn","agency":"Rbn","office":"Hill"},{"name":"Hal Rbn","agency":"Rbn","office":"Vale"}]}'); select agency_id into ag from public.licensees where name = 'Gus Rbn';
  perform public.agent_directory_correct('agency', ag, 'agency', '"Rbnn"');
  j := public.agent_directory_refresh(b || '{"full":false,"rows":[{"name":"Gus Rbn","agency":"Rbnn","office":"Hill"},{"name":"Ida Rbn","agency":"Rbn"},{"name":"Jan Rbn","agency":"Rbn"}]}');
  out := out || 'someone new with no office joins that agency''s one office, else one with no name: ' || (ok and (j->'places'->>'added')::int = 0 and (select bool_and(a.agency = 'Rbn' and a.office = 'Vale') and count(*) = 2 from public.licensees p join public.agencies a on a.id = p.agency_id where p.name in ('Ida Rbn', 'Jan Rbn'))) || '; ';
  -- the last batch again, when a record it filed is no longer there: nothing is said of a record that isn't
  j := public.agent_directory_refresh(b || '{"full":false,"rows":[{"name":"Kay Rbn","agency":"Rbk","office":"Hill"},{"name":"Lil Rbn","agency":"Rbk","office":"Hill"}]}'); x := (j->'outcomes'->0->>'id')::uuid; pb := (j->'outcomes'->1->>'id')::uuid;
  delete from public.licensees where id = x;
  j := public.agent_directory_refresh(b || '{"full":false,"rows":[{"name":"Kay Rbn","agency":"Rbk","office":"Hill"},{"name":"Lil Rbn","agency":"Rbk","office":"Hill"}]}');
  ok := (j->>'added')::int = 1 and (j->>'same')::int = 1 and (j->>'changed')::int = 0 and j->'outcomes'->0->>'outcome' = 'added' and (select count(*) = 1 from public.licensees where id = (j->'outcomes'->0->>'id')::uuid and name = 'Kay Rbn') and (j->'outcomes'->1->>'id')::uuid = pb;
  j2 := b || '{"list":"lawyers","source":"nzls","full":false,"rows":[{"name":"Kay Rblaw","firm":"Rbk Law","email":"kay@example.com"}]}'; j := public.agent_directory_refresh(j2); x := (j->'outcomes'->0->>'id')::uuid; update public.lawyers set name = 'Kay Rbold' where id = x;
  delete from public.lawyers where id = x; insert into public.lawyers (name, email, source, first_seen, last_seen) values ('Kay Rblaw', 'kay@example.com', 'nzls', td, td) returning id into x;
  j := public.agent_directory_refresh(j2);
  out := out || 'the last batch again, a record it filed gone from the tables: that row is matched afresh, and says what it did: ' || (ok and (j->'outcomes'->0->>'id')::uuid = x and j->'outcomes'->0->>'outcome' = 'changed' and (select count(*) = 1 from public.lawyers where name = 'Kay Rblaw')) || '; ';
  -- an agency of signs only, with a bar in it, is one office however often it is read
  begin perform public.agent_directory_refresh(b || '{"rows":[{"name":"Vi Rbv","agency":"|","office":"|"}]}'); j := public.agent_directory_refresh(b || '{"rows":[{"name":"Vi Rbv","agency":"|","office":"|"}]}'); e := ''; exception when others then e := sqlerrm; end;
  out := out || 'an agency named only in signs is one office: ' || (e = '' and (j->>'same')::int = 1 and (j->'places'->>'same')::int = 1) || '; ';
  rows_ := '[{"name":"Wa Rbw","agency":"Rbw","office":"Hill","company":"Rbzed Limited"},{"name":"Wb Rbw","agency":"Rbw","office":"Hill","company":"Rbacme Limited"},{"name":"Wc Rbw","agency":"Rbw","office":"Hill","company":"RBZED Ltd"},
    {"name":"Wd Rbw","agency":"Rbw","office":"Vale","company":"Rbb Limited"},{"name":"We Rbw","agency":"Rbw","office":"Vale","company":"Rba Limited"},{"name":"Wf Rbw","agency":"Rbw","office":"Rise","company":"Rba Limited"},{"name":"Wg Rbw","agency":"Rbw","office":"Rise","company":"RBA LTD"}]';
  j := public.agent_directory_refresh(b || jsonb_build_object('rows', rows_));
  j2 := public.agent_directory_refresh(b || jsonb_build_object('rows', (select jsonb_agg(q.x order by q.o desc) from jsonb_array_elements(rows_) with ordinality q(x, o))));
  out := out || 'two companies for one office: the one most rows name, then the first by name, whatever the order: ' || ((select string_agg(office || '=' || company, ',' order by office) = 'Hill=RBZED Ltd,Rise=RBA LTD,Vale=Rba Limited' from public.agencies where agency = 'Rbw')
    and (j2->>'same')::int = 7 and (j2->'places'->>'same')::int = 3) || '; and the run names the office, "Ltd" and "Limited" being one: ' || (jsonb_array_length(j->'notes') = 2 and j->'notes'->0->>'name' = 'Rbw, Hill' and j->'notes'->0->'n' = 'null'
    and j->'notes'->0->>'note' = 'the rows for this office name 2 licensed companies (RBZED Ltd; Rbacme Limited): "RBZED Ltd" was used' and j->'notes'->1->>'name' = 'Rbw, Vale' and jsonb_array_length(j2->'notes') = 2) || '; ';
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Xi Rbx","agency":"Rbx","office":"Hill","licence_number":"99900051"}]}');
  j2 := public.agent_directory_refresh(b || '{"rows":[{"name":"Xi Rbx","agency":"Rbx","office":"Hill","licence_number":"99900052"}]}');
  ok := (j2->'outcomes'->0->'id' = j->'outcomes'->0->'id') and jsonb_array_length(j2->'notes') = 1 and j2->'notes'->0->>'note' = 'the same name at the same office, now with another licence number: taken as the same person';
  j2 := public.agent_directory_refresh(b || '{"rows":[{"name":"Xi Rbx","agency":"Rbx","office":"Hill","licence_number":"99900052"}]}');
  out := out || 'the same name at the same office with another licence number is said, once: ' || (ok and jsonb_array_length(j2->'notes') = 0) || '; ';
  n := 0;
  foreach e in array array['agents', 'lawyers'] loop begin perform public.agent_directory_refresh(b || jsonb_build_object('list', e, 'source', 'tim', 'full', false, 'rows', (select jsonb_agg(jsonb_build_object('name', 'Rbover ' || g)) from generate_series(1, 2001) g)));
    exception when others then if sqlerrm = 'At most 2,000 rows in one batch' then n := n + 1; end if; end; end loop;
  out := out || 'two thousand rows at most: ' || (n = 2) || '; ';

  -- ── a register's worth, and its time ──
  t0 := clock_timestamp();
  b := jsonb_build_object('format', 'mre.directory/1', 'list', 'agents', 'source', 'rea', 'gathered_on', td, 'full', true, 'allow_fewer', true, 'rows', (select jsonb_agg(jsonb_build_object('name', 'Rbmany Person' || g, 'agency', 'Rbmany ' || g % 60, 'office', 'Rboffice ' || g % 7,
    'company', 'Rbmany Limited', 'licence_number', (99910000 + g)::text)) from generate_series(1, 1500) g));
  j := public.agent_directory_refresh(b); ms := extract(epoch from clock_timestamp() - t0) * 1000; t0 := clock_timestamp();
  j2 := public.agent_directory_refresh(b); n := extract(epoch from clock_timestamp() - t0) * 1000;
  out := out || '1,500 agents load, and load again with nothing changed: ' || ((j->>'added')::int = 1500 and (j2->>'same')::int = 1500 and (j2->>'gone')::int = 0) || '; each inside 4 seconds (the site''s own limit is 8): ' || (ms < 4000 and n < 4000) || '; ';
  t0 := clock_timestamp(); j := public.agent_directory('agents', 'person77 rboffice'); n := extract(epoch from clock_timestamp() - t0) * 1000;
  out := out || 'and a search of them inside a second: ' || ((j->>'total')::int = 11 and n < 1000) || '; ';
  b := jsonb_build_object('format', 'mre.directory/1', 'list', 'lawyers', 'source', 'nzls', 'gathered_on', td, 'full', true, 'allow_fewer', true, 'rows', (select jsonb_agg(jsonb_build_object('name', 'Rbmany Person' || g, 'firm', 'Rbmany Law ' || g % 90, 'areas', jsonb_build_array('Property'),
    'firm_phone', '03 999 9' || g % 90, 'email', 'rb' || g || '@example.com')) from generate_series(1, 700) g));
  t0 := clock_timestamp(); j := public.agent_directory_refresh(b); ms := extract(epoch from clock_timestamp() - t0) * 1000; t0 := clock_timestamp();
  j2 := public.agent_directory_refresh(b); n := extract(epoch from clock_timestamp() - t0) * 1000;
  out := out || '700 lawyers the same: ' || ((j->>'added')::int = 700 and (j->'places'->>'added')::int = 90 and (j2->>'same')::int = 700 and ms < 4000 and n < 4000) || '; ';
  -- two people told apart only by their office, or by their phone, sent the other way round: still nobody moves
  b := jsonb_build_object('format', 'mre.directory/1', 'list', 'agents', 'source', 'rea', 'gathered_on', td, 'full', false, 'rows', '[{"name":"Rbtwin Agent","agency":"Rbtwin Co","office":"Rbhill","licence_number":"99977001"},
    {"name":"Rbtwin Agent","agency":"Rbtwin Co","office":"Rbvale","licence_number":"99977001"}]'::jsonb);
  j := public.agent_directory_refresh(b); j2 := public.agent_directory_refresh(b || jsonb_build_object('rows', jsonb_build_array(b->'rows'->1, b->'rows'->0)));
  ok := (j->>'added')::int = 2 and (j2->>'same')::int = 2 and j->'outcomes'->0->'id' = j2->'outcomes'->1->'id';
  b := jsonb_build_object('format', 'mre.directory/1', 'list', 'lawyers', 'source', 'nzls', 'gathered_on', td, 'full', false, 'rows', '[{"name":"Rbtwin Lawyer","firm":"Rbtwin Law","email":"rbtwin@example.com","phone":"03 999 7001"},
    {"name":"Rbtwin Lawyer","firm":"Rbtwin Law","email":"rbtwin@example.com","phone":"03 999 7002"}]'::jsonb);
  j := public.agent_directory_refresh(b); j2 := public.agent_directory_refresh(b || jsonb_build_object('rows', jsonb_build_array(b->'rows'->1, b->'rows'->0)));
  out := out || 'two people alike but for the office or the phone, sent the other way round, stay themselves: ' || (ok and (j->>'added')::int = 2 and (j2->>'same')::int = 2 and j->'outcomes'->0->'id' = j2->'outcomes'->1->'id') || '; ';
  select md5(coalesce(string_agg(to_jsonb(a)::text, ',' order by to_jsonb(a)::text), '')) into ag_after from public.agents a;
  out := out || 'who may sign in is untouched: ' || (ag_before = ag_after) || '; ';

  -- ── as the site reaches it: signed in, never straight at the tables ──
  set local role authenticated;
  begin select count(*) into n from public.lawyers; exception when others then n := -1; end;
  out := out || 'Tim, signed in, can read the lists: ' || (n > 700) || '; ';
  ok := true;
  foreach e in array tabs loop
    begin execute format('update public.%I set id = id where false', e); ok := false; exception when insufficient_privilege then null; end;
    begin execute format('delete from public.%I where false', e); ok := false; exception when insufficient_privilege then null; end;
    begin execute format('insert into public.%I default values', e); ok := false; exception when insufficient_privilege then null; end;
  end loop;
  out := out || 'and even he can''t write to a table directly: ' || ok || '; ';
  begin perform 1 from public.directory_lawyers_read(); ok := false; exception when insufficient_privilege then ok := true; end;
  out := out || 'nor call the internal reader: ' || ok || '; ';
  perform set_config('request.jwt.claims', stranger, true); n := 0;
  foreach e in array tabs loop execute format('select count(*) from public.%I', e) into ms; n := n + ms; end loop;
  out := out || 'a vendor signed in reads nothing: ' || (n = 0) || '; ';
  reset role; set local role anon; n := 0;
  foreach e in array tabs loop begin execute format('select 1 from public.%I', e); exception when insufficient_privilege then n := n + 1; end; end loop;
  begin perform public.agent_directory('lawyers'); exception when insufficient_privilege then n := n + 1; end;
  out := out || 'nobody signed in reaches nothing: ' || (n = 7) || '; ';
  reset role;

  n := (length(out) - length(replace(out, ': false', ''))) / length(': false');
  if out is null then out := 'A CHECK CAME BACK EMPTY'; n := 1; end if;
  raise exception 'ROLLBACK % %', case when n = 0 then 'all checks passed. ' else n || ' CHECKS FAILED. ' end, out;
end $t$;
