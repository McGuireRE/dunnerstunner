-- 100: portal security (parts B and C of onboarding/SECURITY-PLAN.md). Additive: no table, column or row changes.
-- 1) is_agent() also asks for the sign-in code, once the account has one: a session that has given the code (aal2) is the agent, and so
--    is any session of an account with no verified code (as today). A token with no user id counts as having none. Same name, language,
--    volatility, security, search path, owner and grants. Nothing changes until a code is set up.
-- 2) Tidier grants on internal Quiet List helpers: they are only called inside the database, by functions and a trigger that keep working.
-- Undo: 100_portal_security_undo.sql

create or replace function public.is_agent()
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
revoke execute on function public.ql_listing_ref() from public, anon, authenticated;
