-- Rollback test for migration 076 (tests/settings-where-rollback.js puts the migration inside the block). One statement applies it, runs
-- the checks and then raises, which undoes it all: nothing is kept. Lower case reads as expected; CAPITALS or "false" mean something was
-- wrong; the first line counts them. It reads the settings row and changes it inside the block only. Nothing is texted or emailed, and
-- it prints true or false only. It cannot show the refusal itself on live: safeupdate is not loaded for the SQL editor (tests/
-- sql-where.test.js covers that, and the first replies read after go-live proves it).
do $t$
declare out text := ''; j jsonb; ok boolean; s public.offer_settings; b public.offer_settings; r record;
  four text[] := array['report_texts_replies_state', 'agent_offer_settings', 'agent_offer_negotiation_setting', 'agent_offer_link_changes_default'];
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  others_before text; others_after text; four_before jsonb; meta_before text; meta_after text;
begin
  -- the four must be exactly the bodies 076 was written from: stop at once if not
  select jsonb_object_agg(p.proname, p.prosrc) into four_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(four);
  if (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(four)) <> 4 then raise exception 'STOPPED: the four functions are not all here once'; end if;
  if exists (select 1 from (values ('report_texts_replies_state', '7a81d7da4d2ea03e9431487d2743f667'), ('agent_offer_settings', '5a25b11455204a40df079a1324746be9'),
      ('agent_offer_negotiation_setting', 'bfc35d24ccae30f789ac6967b50d2d0d'), ('agent_offer_link_changes_default', '5b7bff6bdf7d253470903e8c2d6c7686')) x(n, m)
      where md5(four_before->>x.n) is distinct from x.m) then raise exception 'STOPPED: one of the four is not the body 076 was written from, so nothing was run'; end if;
  if (select count(*) from public.offer_settings) <> 1 or not (select id from public.offer_settings) then raise exception 'STOPPED: the settings are not one row'; end if;
  select * into b from public.offer_settings where id;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all(four);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_before
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(four);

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

  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all(four);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_after
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(four);
  out := out || 'no other function changed: ' || (others_before = others_after) || '; the same four, with their owner, grants and security: ' || (meta_before = meta_after) || '; ';
  ok := true;
  for r in select p.proname, p.prosrc from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(four) loop
    ok := ok and r.prosrc <> (four_before->>r.proname) and replace(r.prosrc, ' where id;', ';') = replace(four_before->>r.proname, ' where id;', ';');
  end loop;
  out := out || 'each differs only by "where id": ' || ok || '; ';
  select * into s from public.offer_settings where id;
  out := out || 'applying it changes no setting: ' || (s is not distinct from b) || '; ';

  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_offer_settings(case when b.ks_warn_working_days = 7 then 8 else 7 end);
  perform public.agent_offer_negotiation_setting(not b.resign_every_round);
  perform public.agent_offer_link_changes_default(not b.link_changes_default);
  select * into s from public.offer_settings where id;
  out := out || 'the three offer settings save: ' || (s.ks_warn_working_days = case when b.ks_warn_working_days = 7 then 8 else 7 end and s.resign_every_round = not b.resign_every_round
    and s.link_changes_default = not b.link_changes_default and s.updated_by is not null) || '; ';
  ok := false; begin perform public.agent_offer_settings(0); exception when others then ok := sqlerrm = 'Choose 1 to 60 working days'; end;
  out := out || 'a silly number is still refused: ' || ok || '; ';
  ok := false; perform set_config('request.jwt.claims', '{"email":"rb-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}', true);
  begin perform public.agent_offer_settings(9); exception when others then ok := sqlerrm = 'Only Tim can do this'; end;
  out := out || 'nobody else can save them: ' || ok || '; ';
  perform set_config('request.jwt.claims', '', true);

  update public.offer_settings set texts_on = true, texts_replies_clean_at = null, texts_replies_starved_at = null, texts_starved_told_at = null, texts_stale_told_at = null where id;
  out := out || 'texts held before a clean read: ' || (public.report_texts_hold() = 'stale') || '; ';
  j := public.report_texts_replies_state('clean');
  out := out || 'a clean read is kept and lifts the hold: ' || (j = '{"ok": true, "held": false}'::jsonb and public.report_texts_hold() is null and (select texts_replies_clean_at = now() from public.offer_settings where id)) || '; ';
  j := public.report_texts_replies_state('starved');
  out := out || 'a starved read holds them and tells Tim: ' || ((j->>'held')::boolean and (j->>'tell_tim')::boolean and public.report_texts_hold() = 'starved') || '; ';
  j := public.report_texts_replies_state('starved');
  out := out || 'and tells him once a day: ' || (not (j->>'tell_tim')::boolean) || '; ';
  j := public.report_texts_replies_state('clean');
  out := out || 'a clean read lifts that too: ' || (not (j->>'held')::boolean and (select texts_replies_starved_at is null from public.offer_settings where id)) || '; ';
  out := out || 'nobody signed in or out may call it: ' || (not has_function_privilege('anon', 'public.report_texts_replies_state(text)', 'execute') and not has_function_privilege('authenticated', 'public.report_texts_replies_state(text)', 'execute')) || ';';

  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' then 'PROBLEMS: ' || (select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g')) else 'all checks passed' end || E'\n' || out;
  raise exception 'ROLLBACK %', out;
end $t$;
