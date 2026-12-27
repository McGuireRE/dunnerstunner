-- The practice run for 100 (portal security) on the live database: everything is made and undone inside one block, which always ends by
-- raising "ROLLBACK (n bad) ...", so nothing is kept. Needs Tim's "ready" first. Built into portal-security-practice.sql by
--   node onboarding/tests/portal-security-rollback.js practice > onboarding/tests/portal-security-practice.sql
-- Send "set local statement_timeout = '20s';" in the same call, straight before it. The agent's sign-in and one other account are looked up
-- as it runs and are never printed; it only removes factors it made itself; the listing brings its own number, so no sequence moves.
do $test$
declare
  out text := ''; bad int := 0; n int; total int; b boolean; want boolean; a0 record; a1 record; lid uuid := gen_random_uuid();
  me uuid; mail text; other uuid; fn text; r text; t text; st text; t0 timestamptz := clock_timestamp();
  mine uuid[] := array[gen_random_uuid(), gen_random_uuid(), gen_random_uuid(), gen_random_uuid()];
  fns text[] := array['public.ql_early_ok(public.ql_members,public.ql_listings)', 'public.ql_is_owner(text)', 'public.ql_member_sees(public.ql_members,public.ql_listings)', 'public.ql_share_json(public.ql_listings)', 'public.ql_qualifies(public.ql_members,public.ql_listings)', 'public.ql_listing_ref()'];
  acl0 jsonb := '{}'; acl1 jsonb := '{}';
begin
  select u.id, u.email into me, mail from auth.users u join public.agents a on lower(a.email) = lower(u.email) limit 1;
  select u.id into other from auth.users u where not exists (select 1 from public.ql_members m where m.user_id = u.id) and not exists (select 1 from public.agents a where lower(a.email) = lower(u.email)) limit 1;
  if me is null or other is null then raise exception 'ROLLBACK stopped: the accounts it needs are not there'; end if;
  if exists (select 1 from auth.mfa_factors) then raise exception 'ROLLBACK stopped: an account already has a second step'; end if;
  select count(*) into total from public.market_sales;
  if total = 0 then raise exception 'ROLLBACK stopped: no sales to read'; end if;

  -- the picture before
  select prosrc, provolatile, prosecdef, proconfig::text cfg, proowner, prolang, prorettype, proacl::text acl into a0 from pg_proc where oid = 'public.is_agent()'::regprocedure;
  foreach fn in array fns loop acl0 := acl0 || jsonb_build_object(fn, (select array(select x::text from unnest(proacl) x order by 1) from pg_proc where oid = fn::regprocedure)); end loop;
  execute $mig$create or replace function public.is_agent()
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (select 1 from public.agents a where lower(a.email) = lower(coalesce(auth.jwt()->>'email','')))
    and (coalesce(auth.jwt()->>'aal','') = 'aal2'
      or not exists (select 1 from auth.mfa_factors f where f.user_id::text = auth.jwt()->>'sub' and f.status = 'verified'));
$function$;

revoke execute on function public.ql_early_ok(public.ql_members, public.ql_listings) from public, anon, authenticated;
revoke execute on function public.ql_is_owner(text) from public, anon, authenticated;
revoke execute on function public.ql_member_sees(public.ql_members, public.ql_listings) from public, anon, authenticated;
revoke execute on function public.ql_share_json(public.ql_listings) from public, anon, authenticated;
revoke execute on function public.ql_qualifies(public.ql_members, public.ql_listings) from public, anon, authenticated;
revoke execute on function public.ql_listing_ref() from public, anon, authenticated;$mig$;
  select prosrc, provolatile, prosecdef, proconfig::text cfg, proowner, prolang, prorettype, proacl::text acl into a1 from pg_proc where oid = 'public.is_agent()'::regprocedure;
  if a0.prosrc is not distinct from a1.prosrc then bad := bad + 1; out := out || ' FAIL the rule did not change;'; end if;
  if (a0.provolatile, a0.prosecdef, a0.cfg, a0.proowner, a0.prolang, a0.prorettype, a0.acl) is distinct from (a1.provolatile, a1.prosecdef, a1.cfg, a1.proowner, a1.prolang, a1.prorettype, a1.acl) then bad := bad + 1; out := out || ' FAIL same shape and grants;'; else out := out || ' ok same shape and grants;'; end if;
  if has_function_privilege('anon', 'public.is_agent()', 'execute') then bad := bad + 1; out := out || ' FAIL anon can call is_agent;'; end if;

  -- is_agent(), each case as the signed-in role; the sales behind it must be all there or not there at all
  for t, want in select * from (values
    ('no factor, aal1', true), ('no factor, no aal', true), ('no factor, capital letters in the email', true), ('unverified factor, aal1', true), ('verified factor, aal1', false), ('verified factor, no aal', false), ('verified factor, aal2', true),
    ('someone else''s factor, aal1', true), ('not an agent, no factor', false), ('not an agent, aal2', false), ('no email', false), ('no token', false)) v(a, c)
  loop
    delete from auth.mfa_factors where id = any (mine);
    for n in 1..3 loop
      st := case when t like 'unverified%' and n = 1 then 'unverified' when t like 'verified%' then case when n = 3 then 'unverified' else 'verified' end end;
      if st is not null then insert into auth.mfa_factors (id, user_id, friendly_name, factor_type, status, created_at, updated_at) values (mine[n], me, 'practice ' || n, 'totp', st::auth.factor_status, now(), now()); end if;
    end loop;
    if t like 'someone%' then insert into auth.mfa_factors (id, user_id, friendly_name, factor_type, status, created_at, updated_at) values (mine[4], other, 'practice 4', 'totp', 'verified', now(), now()); end if;
    perform set_config('request.jwt.claims', case when t = 'no token' then '' else (jsonb_strip_nulls(jsonb_build_object(
      'email', case when t like 'not an agent%' then 'practice@example.test' when t = 'no email' then null when t like '%capital%' then upper(mail) else mail end,
      'sub', case when t like 'not an agent%' then other else me end, 'role', 'authenticated',
      'aal', case when t like '%aal2' then 'aal2' when t like '%no aal' then null else 'aal1' end)))::text end, true);
    set local role authenticated;
    b := public.is_agent();
    select count(*) into n from public.market_sales;
    reset role;
    if b is distinct from want or n <> (case when want then total else 0 end) then bad := bad + 1; out := out || ' FAIL ' || t || ' (' || coalesce(b::text, 'null') || ', rows ' || n || ');'; else out := out || ' ok ' || t || ';'; end if;
  end loop;

  -- a write while the code is due, and the pages' own reach into the factors
  delete from auth.mfa_factors where id = any (mine);
  insert into auth.mfa_factors (id, user_id, friendly_name, factor_type, status, created_at, updated_at) values (mine[1], me, 'practice 1', 'totp', 'verified', now(), now());
  perform set_config('request.jwt.claims', jsonb_build_object('email', mail, 'sub', me, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  begin set local role authenticated; insert into public.ql_listings (id, ref) values (lid, 'PRACTICE'); reset role; bad := bad + 1; out := out || ' FAIL a write while the code is due;'; exception when insufficient_privilege then reset role; out := out || ' ok a write is refused while the code is due;'; end;
  begin set local role authenticated; perform 1 from auth.mfa_factors; reset role; bad := bad + 1; out := out || ' FAIL a page can read the factors;'; exception when insufficient_privilege then reset role; out := out || ' ok pages can not read the factors;'; end;

  -- the helpers: closed to the pages' roles, kept for service_role and the owner
  foreach fn in array fns loop
    foreach r in array array['anon', 'authenticated'] loop
      if has_function_privilege(r, fn, 'execute') then bad := bad + 1; out := out || ' FAIL ' || r || ' ' || fn || ';'; end if;
    end loop;
    if exists (select 1 from pg_proc p, aclexplode(p.proacl) x where p.oid = fn::regprocedure and x.grantee = 0) then bad := bad + 1; out := out || ' FAIL public ' || fn || ';'; end if;
    if not has_function_privilege('service_role', fn, 'execute') then bad := bad + 1; out := out || ' FAIL service_role ' || fn || ';'; end if;
  end loop;
  out := out || ' ok grants looked at;';

  -- and what calls them still works, for the agent, a member and a visitor
  insert into public.ql_members (user_id, email, status, qualified_to) values (other, 'practice@example.test', 'approved', 900000);
  perform set_config('request.jwt.claims', jsonb_build_object('email', mail, 'sub', me, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  insert into public.ql_listings (id, ref, status, share_enabled, share_slug, headline, qualify_price) values (lid, 'PRACTICE', 'live', true, 'practice-sample', 'Practice sample', 500000);
  update public.ql_listings set published_at = now() - interval '3 days' where id = lid;
  select count(*) into n from public.ql_qualified_members(lid) q where q.user_id = other; reset role;
  if (select published_at from public.ql_listings where id = lid) is null then bad := bad + 1; out := out || ' FAIL the listing trigger;'; else out := out || ' ok the agent adds a listing;'; end if;
  if n <> 1 then bad := bad + 1; out := out || ' FAIL qualified members;'; else out := out || ' ok qualified members;'; end if;
  perform set_config('request.jwt.claims', jsonb_build_object('email', 'practice@example.test', 'sub', other, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  set local role authenticated; b := public.ql_can_see(lid); reset role;
  if b is not true then bad := bad + 1; out := out || ' FAIL member sees;'; else out := out || ' ok a member still sees the listing;'; end if;
  perform set_config('request.jwt.claims', '', true);
  set local role anon; b := (public.ql_share_page('practice-sample')->>'headline') = 'Practice sample'; reset role;
  if b is not true then bad := bad + 1; out := out || ' FAIL share page;'; else out := out || ' ok the share page still opens;'; end if;
  begin set local role anon; perform public.ql_is_owner('x'); reset role; bad := bad + 1; out := out || ' FAIL a direct call;'; exception when insufficient_privilege then reset role; out := out || ' ok a direct call is refused;'; end;

  -- twice over changes nothing, and the undo puts everything back as it was
  execute $mig$create or replace function public.is_agent()
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (select 1 from public.agents a where lower(a.email) = lower(coalesce(auth.jwt()->>'email','')))
    and (coalesce(auth.jwt()->>'aal','') = 'aal2'
      or not exists (select 1 from auth.mfa_factors f where f.user_id::text = auth.jwt()->>'sub' and f.status = 'verified'));
$function$;

revoke execute on function public.ql_early_ok(public.ql_members, public.ql_listings) from public, anon, authenticated;
revoke execute on function public.ql_is_owner(text) from public, anon, authenticated;
revoke execute on function public.ql_member_sees(public.ql_members, public.ql_listings) from public, anon, authenticated;
revoke execute on function public.ql_share_json(public.ql_listings) from public, anon, authenticated;
revoke execute on function public.ql_qualifies(public.ql_members, public.ql_listings) from public, anon, authenticated;
revoke execute on function public.ql_listing_ref() from public, anon, authenticated;$mig$;
  if (select prosrc from pg_proc where oid = 'public.is_agent()'::regprocedure) is distinct from a1.prosrc then bad := bad + 1; out := out || ' FAIL running it twice;'; else out := out || ' ok running it twice;'; end if;
  execute $mig$create or replace function public.is_agent()
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (select 1 from public.agents a where lower(a.email) = lower(coalesce(auth.jwt()->>'email','')));
$function$;

grant execute on function public.ql_early_ok(public.ql_members, public.ql_listings) to anon, authenticated;
grant execute on function public.ql_is_owner(text) to anon, authenticated;
grant execute on function public.ql_member_sees(public.ql_members, public.ql_listings) to anon, authenticated;
grant execute on function public.ql_share_json(public.ql_listings) to anon, authenticated;
grant execute on function public.ql_qualifies(public.ql_members, public.ql_listings) to public, anon, authenticated;
grant execute on function public.ql_listing_ref() to public, anon, authenticated;$mig$;
  select prosrc, provolatile, prosecdef, proconfig::text cfg, proowner, prolang, prorettype, proacl::text acl into a1 from pg_proc where oid = 'public.is_agent()'::regprocedure;
  if a0 is distinct from a1 then bad := bad + 1; out := out || ' FAIL undo is_agent;'; else out := out || ' ok undo: is_agent word for word;'; end if;
  foreach fn in array fns loop acl1 := acl1 || jsonb_build_object(fn, (select array(select x::text from unnest(proacl) x order by 1) from pg_proc where oid = fn::regprocedure)); end loop;
  if acl0 is distinct from acl1 then bad := bad + 1; out := out || ' FAIL undo grants;'; else out := out || ' ok undo: the grants;'; end if;
  raise exception 'ROLLBACK (% bad) in % ms:%', bad, round(extract(epoch from clock_timestamp() - t0) * 1000), out;
end $test$;
