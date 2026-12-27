-- The undo for 100_portal_security.sql, kept ready and NOT applied. It puts is_agent() back word for word as it was before 100, and the
-- Quiet List helper grants as they were. Run part 1 alone to stop the database asking for the sign-in code (the pages still show the code
-- page to a device whose account has one). No data is touched either way.

-- part 1: is_agent() as before 100
create or replace function public.is_agent()
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (select 1 from public.agents a where lower(a.email) = lower(coalesce(auth.jwt()->>'email','')));
$function$;

-- part 2: the grants as before 100
grant execute on function public.ql_early_ok(public.ql_members, public.ql_listings) to anon, authenticated;
grant execute on function public.ql_is_owner(text) to anon, authenticated;
grant execute on function public.ql_member_sees(public.ql_members, public.ql_listings) to anon, authenticated;
grant execute on function public.ql_share_json(public.ql_listings) to anon, authenticated;
grant execute on function public.ql_qualifies(public.ql_members, public.ql_listings) to public, anon, authenticated;
grant execute on function public.ql_listing_ref() to public, anon, authenticated;
