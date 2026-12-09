-- Testing mode: while private.settings signin_who is 'webmaster', only a webmaster can be sent a sign-in link.
-- Set it to 'everyone' at release. The answer shown to the person asking is the same either way.
insert into private.settings(key, value) values ('signin_who', 'webmaster') on conflict (key) do update set value = excluded.value;
create or replace function public.signin_check(p_email text) returns boolean language plpgsql security definer set search_path = '' as $$
declare v text := lower(trim(p_email));
begin
  if not exists (select 1 from public.person_emails e join public.people p on p.id = e.person_id where e.email = v and p.active
      and (coalesce((select value from private.settings where key = 'signin_who'), 'everyone') <> 'webmaster' or p.level = 'webmaster')) then return false; end if;
  if (select count(*) from private.signin_log where email = v and at > now() - interval '1 hour') >= 5 then return false; end if;
  insert into private.signin_log(email) values (v);
  return true;
end $$;
-- The sender's plain settings, read only by the mail function. The password or key stays a secret, never in the database.
create function public.mail_settings() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) from private.settings
  where key in ('mail_from', 'mail_reply_to', 'smtp_user', 'smtp_host') and value is not null $$;
revoke execute on function public.mail_settings() from public, anon, authenticated;
grant execute on function public.mail_settings() to service_role;
