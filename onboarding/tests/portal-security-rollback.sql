-- Rollback test for 100 (portal security), run on the local stand-in only (see portal-security-standin.sql). Everything is made and
-- undone inside one block: it ends with ROLLBACK and the list of checks, and nothing is kept.
do $test$
declare
  out text := ''; bad int := 0; n int; b boolean; a0 record; a1 record; g0 text; g1 text; lid uuid; mid uuid := gen_random_uuid();
  me uuid := gen_random_uuid(); other uuid := gen_random_uuid(); fn text; r text; t text;
  fns text[] := array['public.ql_early_ok(public.ql_members,public.ql_listings)', 'public.ql_is_owner(text)', 'public.ql_member_sees(public.ql_members,public.ql_listings)', 'public.ql_share_json(public.ql_listings)', 'public.ql_qualifies(public.ql_members,public.ql_listings)', 'public.ql_listing_ref()'];
  acl0 jsonb := '{}'; acl1 jsonb;
begin
  -- the picture before
  select prosrc, provolatile, prosecdef, proconfig::text cfg, proowner, prolang, prorettype, proacl::text acl into a0 from pg_proc where oid = 'public.is_agent()'::regprocedure;
  foreach fn in array fns loop acl0 := acl0 || jsonb_build_object(fn, (select array(select x::text from unnest(proacl) x order by 1) from pg_proc where oid = fn::regprocedure)); end loop;
  execute $mig$__MIGRATION__$mig$;
  select prosrc, provolatile, prosecdef, proconfig::text cfg, proowner, prolang, prorettype, proacl::text acl into a1 from pg_proc where oid = 'public.is_agent()'::regprocedure;
  if (a0.provolatile, a0.prosecdef, a0.cfg, a0.proowner, a0.prolang, a0.prorettype, a0.acl) is distinct from (a1.provolatile, a1.prosecdef, a1.cfg, a1.proowner, a1.prolang, a1.prorettype, a1.acl) then bad := bad + 1; out := out || ' FAIL same shape and grants;'; else out := out || ' ok same shape and grants;'; end if;
  if has_function_privilege('anon', 'public.is_agent()', 'execute') then bad := bad + 1; out := out || ' FAIL anon can call is_agent;'; else out := out || ' ok anon still can not call is_agent;'; end if;

  -- is_agent(), each case as the signed-in role
  for t, b in select * from (values
    ('no factor, aal1', true), ('no factor, no aal', true), ('no factor, capital letters in the email', true), ('unverified factor, aal1', true), ('verified factor, aal1', false), ('verified factor, no aal', false), ('verified factor, aal2', true),
    ('verified factor, no user id', true), ('verified factor, an odd user id', true), ('someone else''s factor, aal1', true), ('not an agent, no factor', false), ('not an agent, aal2', false), ('not an agent, verified factor, aal2', false), ('no email', false), ('no token', false)) v(a, c)
  loop
    delete from auth.mfa_factors;
    if t like 'unverified%' then insert into auth.mfa_factors (user_id, status) values (me, 'unverified'); end if;
    if t like 'verified%' or t like '%, verified%' then insert into auth.mfa_factors (user_id, status) values (me, 'verified'), (me, 'verified'), (me, 'unverified'); end if;
    if t like 'someone%' then insert into auth.mfa_factors (user_id, status) values (other, 'verified'); end if;
    perform set_config('request.jwt.claims', case when t = 'no token' then '' else (jsonb_strip_nulls(jsonb_build_object(
      'email', case when t like 'not an agent%' then 'vendor@example.test' when t = 'no email' then null when t like '%capital%' then 'Agent@Example.TEST' else 'agent@example.test' end,
      'sub', case when t like '%no user id' then null when t like '%odd user id' then 'not-a-uuid' else me::text end,
      'aal', case when t like '%aal2' then 'aal2' when t like '%no aal' then null else 'aal1' end)))::text end, true);
    set local role authenticated;
    b := public.is_agent() is not distinct from b;
    -- the same answer from a table behind the usual rule
    select count(*) into n from (select 1 from public.market_sales limit 5) x;
    reset role;
    if not b then bad := bad + 1; out := out || ' FAIL ' || t || ';'; else out := out || ' ok ' || t || ' (rows ' || n || ');'; end if;
  end loop;
  -- 15 cases above, and the rule reads the same way: rows for the agent, none while the code is due
  delete from auth.mfa_factors; insert into auth.mfa_factors (user_id, status) values (me, 'verified');
  perform set_config('request.jwt.claims', jsonb_build_object('email', 'agent@example.test', 'sub', me, 'aal', 'aal1')::text, true);
  set local role authenticated; select count(*) into n from public.market_sales; reset role;
  if n <> 0 then bad := bad + 1; out := out || ' FAIL rows while the code is due;'; else out := out || ' ok no rows while the code is due;'; end if;
  begin set local role authenticated; insert into public.market_sales (address) values ('x'); reset role; bad := bad + 1; out := out || ' FAIL a write while the code is due;'; exception when others then reset role; out := out || ' ok a write is refused while the code is due;'; end;
  perform set_config('request.jwt.claims', jsonb_build_object('email', 'agent@example.test', 'sub', me, 'aal', 'aal2')::text, true);
  set local role authenticated; select count(*) into n from public.market_sales; reset role;
  if n < 1000 then bad := bad + 1; out := out || ' FAIL rows after the code;'; else out := out || ' ok ' || n || ' rows after the code;'; end if;
  begin set local role authenticated; perform 1 from auth.mfa_factors; reset role; bad := bad + 1; out := out || ' FAIL a page can read auth.mfa_factors;'; exception when insufficient_privilege then reset role; out := out || ' ok pages can not read auth.mfa_factors;'; end;

  -- the helpers: closed to the pages' roles, kept for service_role and the owner
  foreach fn in array fns loop
    foreach r in array array['anon', 'authenticated'] loop
      if has_function_privilege(r, fn, 'execute') then bad := bad + 1; out := out || ' FAIL ' || r || ' ' || fn || ';'; end if;
    end loop;
    if exists (select 1 from pg_proc p, aclexplode(p.proacl) x where p.oid = fn::regprocedure and x.grantee = 0) then bad := bad + 1; out := out || ' FAIL public ' || fn || ';'; end if;
    if not has_function_privilege('service_role', fn, 'execute') then bad := bad + 1; out := out || ' FAIL service_role ' || fn || ';'; end if;
    out := out || ' ok grants ' || split_part(split_part(fn, '(', 1), '.', 2) || ';';
  end loop;
  -- and what calls them still works, for a member, a visitor and the agent
  insert into public.ql_members (id, user_id, email, status, qualified_to) values (mid, other, 'member@example.test', 'approved', 900000);
  set local role authenticated;   -- the agent, code given: the insert goes through the rule and the trigger
  insert into public.ql_listings (status, published_at, share_enabled, share_slug, headline, qualify_price) values ('live', now() - interval '3 days', true, 'sample', 'Sample home', 500000) returning id into lid;
  select count(*) into n from public.ql_qualified_members(lid); reset role;
  if (select ref from public.ql_listings where id = lid) !~ '^QL-[0-9]{4}$' then bad := bad + 1; out := out || ' FAIL trigger ref;'; else out := out || ' ok the listing still gets its number;'; end if;
  if n <> 1 then bad := bad + 1; out := out || ' FAIL qualified members;'; else out := out || ' ok qualified members;'; end if;
  perform set_config('request.jwt.claims', jsonb_build_object('email', 'member@example.test', 'sub', other, 'aal', 'aal1')::text, true);
  set local role authenticated; b := public.ql_can_see(lid); reset role;
  if b is not true then bad := bad + 1; out := out || ' FAIL member sees;'; else out := out || ' ok a member still sees the listing;'; end if;
  perform set_config('request.jwt.claims', '', true);
  set local role anon; b := (public.ql_share_page('sample')->>'headline') = 'Sample home'; reset role;
  if b is not true then bad := bad + 1; out := out || ' FAIL share page;'; else out := out || ' ok the share page still opens to anyone;'; end if;
  begin set local role anon; perform public.ql_is_owner('x'); reset role; bad := bad + 1; out := out || ' FAIL anon called a helper;'; exception when insufficient_privilege then reset role; out := out || ' ok a direct call is refused;'; end;

  -- twice over changes nothing, and the undo puts everything back as it was
  execute $mig$__MIGRATION__$mig$;
  out := out || ' ok running it twice;';
  execute $mig$__UNDO__$mig$;
  select prosrc, provolatile, prosecdef, proconfig::text cfg, proowner, prolang, prorettype, proacl::text acl into a1 from pg_proc where oid = 'public.is_agent()'::regprocedure;
  if a0 is distinct from a1 then bad := bad + 1; out := out || ' FAIL undo is_agent;'; else out := out || ' ok undo: is_agent word for word;'; end if;
  acl1 := '{}'; foreach fn in array fns loop acl1 := acl1 || jsonb_build_object(fn, (select array(select x::text from unnest(proacl) x order by 1) from pg_proc where oid = fn::regprocedure)); end loop;
  if acl0 is distinct from acl1 then bad := bad + 1; out := out || ' FAIL undo grants ' || acl0::text || ' / ' || acl1::text || ';'; else out := out || ' ok undo: the grants;'; end if;
  raise exception 'ROLLBACK (% bad)%', bad, out;
end $test$;
