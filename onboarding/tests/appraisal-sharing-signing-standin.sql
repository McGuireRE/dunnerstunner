-- For the local stand-in only, NEVER the live project (tests/appraisal-sharing-chain.sh runs it after tests/pg-standin-agency.sql and
-- pg-standin-signatures.sql). What 092's changes to signing and to claiming an agreement lean on:
--   claim_my_agreements   live's body word for word (md5 of prosrc fac87d7a188eeae732dac60f381c5026, read 24 December 2026; it is in no
--                         migration). Its attributes and grants are assumed: security definer, search_path public, signed-in people only.
--   cooling_off_deadline  NOT live's: one day later, no weekends or holidays (092 only passes its answer on, unchanged).
-- And offer_hits, its first columns only, for 068 to 079 (the chain script copies the leads tables they hang off word for word).
-- 068 to 079 are here so 092 goes on after them, as it will on live; nothing of theirs is run here (their own tests do that).
do $$ begin if current_database() = 'postgres' then raise exception 'This file is for the local stand-in only'; end if; end $$;
create or replace function public.claim_my_agreements() returns setof uuid
language plpgsql security definer set search_path to 'public' as $function$
declare em text := lower(coalesce(auth.jwt()->>'email',''));
begin
  if auth.uid() is null or em = '' then return; end if;
  update public.agreement_people set user_id = auth.uid()
   where lower(email) = em and user_id is null;
  return query select distinct p.agreement_id from public.agreement_people p
    join public.agreements a on a.id = p.agreement_id
   where p.user_id = auth.uid() and a.status <> 'draft';
end $function$;
revoke all on function public.claim_my_agreements() from public, anon;
grant execute on function public.claim_my_agreements() to authenticated;
do $$ begin if (select md5(prosrc) from pg_proc where oid = 'public.claim_my_agreements()'::regprocedure) <> 'fac87d7a188eeae732dac60f381c5026' then
  raise exception 'claim_my_agreements here is not live''s body'; end if; end $$;
create or replace function public.cooling_off_deadline(copy_given timestamptz, unsolicited boolean) returns timestamptz language sql stable as $$ select copy_given + interval '1 day' $$;

create table if not exists public.offer_hits (id bigint generated always as identity primary key, kind text not null constraint offer_hits_kind_check check (kind <> ''), at timestamptz not null default now(), key text);
