-- 076: five settings updates that never said which row they were for (found 23 December 2026, the first time texts were switched on).
-- NOT applied. Written and tested on the local stand-in only (tests/settings-where-rollback.js).
--
-- Supabase loads the safeupdate extension for every call that comes through the site's API (the portal, and the functions):
-- any UPDATE or DELETE with no WHERE is refused there ("UPDATE requires a WHERE clause"), inside a security definer function too. It is
-- not loaded for the SQL editor or a migration, so 071's practice run on live did not meet it. offer_settings holds one row (id is a
-- boolean primary key, always true), and these five updates left the WHERE out:
--   report_texts_replies_state        from 071: 'clean' and 'starved'. A clean read of the replies could not be kept, so texts stayed held.
--   agent_offer_settings              from 018: the working days of warning before a key date.
--   agent_offer_negotiation_setting   from 024: sign again on every round.
--   agent_offer_link_changes_default  from 024: let them make changes from their link, by default.
-- Each now ends in "where id". Nothing else in the four functions changes; create or replace keeps their owner, grants, security definer
-- and search_path. No new table, column, policy, trigger or index, and no stored row changes. tests/sql-where.test.js finds this kind of
-- line in any later migration.
-- Undo: the same four functions again from 071, 018 and 024.

create or replace function public.report_texts_replies_state(p_state text) returns jsonb language plpgsql security definer set search_path = public as $$
declare told timestamptz; st jsonb;
begin
  if p_state = 'clean' then
    update public.offer_settings set texts_replies_starved_at = null, texts_replies_clean_at = now() where id;   -- (fourth review) clean_at
    return jsonb_build_object('ok', true, 'held', public.report_texts_held());
  elsif p_state = 'unread' then   -- (fourth review)
    st := public.report_texts_stale_tell();
    return jsonb_build_object('ok', true, 'held', public.report_texts_held(), 'hold', public.report_texts_hold()) || case when st is not null then jsonb_build_object('stale', st) else '{}'::jsonb end;
  elsif p_state = 'stale_unsent' then   -- (fourth review)
    update public.offer_settings set texts_stale_told_at = null where texts_stale_told_at > now() - interval '10 minutes';
    return jsonb_build_object('ok', true, 'held', public.report_texts_held());
  elsif p_state = 'starved' then
    update public.offer_settings set texts_replies_starved_at = coalesce(texts_replies_starved_at, now()) where id;
    update public.offer_settings set texts_starved_told_at = now() where texts_starved_told_at is null or texts_starved_told_at < now() - interval '1 day'
      returning texts_starved_told_at into told;
    if told is null then return jsonb_build_object('ok', true, 'held', true, 'tell_tim', false); end if;
    return jsonb_build_object('ok', true, 'held', true, 'tell_tim', true, 'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id));
  elsif p_state = 'unsent' then
    update public.offer_settings set texts_starved_told_at = null where texts_starved_told_at > now() - interval '10 minutes';
    return jsonb_build_object('ok', true, 'held', public.report_texts_held());
  end if;
  raise exception 'Not a replies state';
end $$;

create or replace function public.agent_offer_settings(p_ks_days int) returns void language plpgsql security definer set search_path = public as $$
declare me text := public.offer_agent();
begin
  if p_ks_days is null or p_ks_days < 1 or p_ks_days > 60 then raise exception 'Choose 1 to 60 working days'; end if;
  update public.offer_settings set ks_warn_working_days = p_ks_days, updated_by = me, updated_at = now() where id;
end $$;

create or replace function public.agent_offer_negotiation_setting(p_resign_every_round boolean) returns void language plpgsql security definer set search_path = public as $$
declare me text := public.offer_agent();
begin
  if p_resign_every_round is null then raise exception 'Choose yes or no'; end if;
  update public.offer_settings set resign_every_round = p_resign_every_round, updated_by = me, updated_at = now() where id;
end $$;

create or replace function public.agent_offer_link_changes_default(p_on boolean) returns void language plpgsql security definer set search_path = public as $$
declare me text := public.offer_agent();
begin
  if p_on is null then raise exception 'Choose yes or no'; end if;
  update public.offer_settings set link_changes_default = p_on, updated_by = me, updated_at = now() where id;
end $$;
