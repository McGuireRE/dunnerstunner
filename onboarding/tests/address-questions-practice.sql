-- Rollback test for migration 079 (tests/address-questions-rollback.js puts the migration inside the block). One statement applies it, runs
-- the checks and then raises, which undoes it all: nothing is kept. Lower case reads as expected; CAPITALS or "false" mean something was
-- wrong; the first line counts them. Everything it adds is invented (people named Rbtest, suburbs Rbvale and Rbhill, mobiles 029 9999
-- 97xx). Nothing is texted or emailed: the database only hands texts to the door, which never sees these. It locks the sign-ups' table and
-- the settings row while it runs (a few seconds). On live: run it at a quiet time, away from 9:45 to 10:30am (the day's texts) and from each
-- quarter hour (:00, :15, :30 and :45, when the replies are read): five minutes past one is a good time. It waits at most 3 seconds for any
-- lock, then stops with everything as it was ("canceling statement due to lock timeout"): run it again a few minutes later.
do $t$
declare out text := ''; j jsonb; j2 jsonb; ok boolean; v text; good text; r record; s public.report_signups; l public.leads; l2 public.leads; today date := (now() at time zone 'Pacific/Auckland')::date;
  t0 timestamptz; tk text; n int; steps text; tks text[] := '{}'; big text; who text;
  three text[] := array['report_public_more', 'report_texts_page', 'agent_report_signups'];
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  others_before text; others_after text; meta_before text; meta_after text; trg_before text; trg_after text; pol_before text; pol_after text; signups_before text; signups_after text; rows_before text; rows_after text; cols int;
begin
  perform set_config('lock_timeout', '3s', true);   -- first, for this block only: never sit in front of a sign-up, a STOP or Tim
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected, so nothing was run'; end if;
  if exists (select 1 from information_schema.columns c where c.table_schema = 'public' and c.table_name = 'report_signups' and c.column_name in ('own_home', 'own_away')) then raise exception 'STOPPED: 079 is here already'; end if;
  -- the three it changes must be exactly the bodies 079 was written from (078's): stop at once if not
  if exists (select 1 from (values ('agent_report_signups', '00872b122db86a81ed189d9ebd9ef0e1'), ('report_public_more', 'fe33dab63570d7d5a339bf9e3b198471'), ('report_texts_page', '8be5a52fa87537264870dfc6b3b5421c')) x(n, m)
      where (select string_agg(md5(p.prosrc), ',') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = x.n) is distinct from x.m) then
    raise exception 'STOPPED: one of the functions is not the body 079 was written from, so nothing was run'; end if;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all(three);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_before
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(three);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg_before from pg_trigger where not tgisinternal;
  select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) into pol_before from pg_policies x;
  select count(*) into cols from information_schema.columns c where c.table_schema = 'public';
  select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into signups_before from public.report_signups x;
  select md5(coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.report_texts x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.text_log x), '')
    || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.leads x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.crm_contacts x), '')) into rows_before;

  alter table public.report_signups add column if not exists own_home text;
alter table public.report_signups drop constraint if exists report_signups_own_home_check;
alter table public.report_signups add constraint report_signups_own_home_check check (own_home in ('elsewhere', 'no') or (own_home like 'in _%' and length(own_home) <= 200));
alter table public.report_signups add column if not exists own_away text;
alter table public.report_signups drop constraint if exists report_signups_own_away_check;
alter table public.report_signups add constraint report_signups_own_away_check check (own_away in ('yes', 'no'));

CREATE OR REPLACE FUNCTION public.report_public_more(p_token text, p_net text, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare n text := public.offer_net(p_net); s public.report_signups; l public.leads; a text; tm text; pid uuid; made boolean; isfile boolean; callnew boolean := false;
  t public.crm_tasks; lines text := ''; prof uuid; profwho uuid; c public.crm_contacts; why text; onlead boolean; note text; mo boolean; mb boolean;
  stepok boolean := false; k public.crm_contacts; hops int := 0; onrec boolean; ask text; tf text;
  ow text; aw text;   -- 079
  pre text := 'Sales report, ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY') || ': ';
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  s := public.report_by_token(p_token);
  if s.id is null or s.opened_at is null or s.lead_id is null then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  if public.offer_hit_count('report_more', 'sig:' || s.id::text, null, interval '1 hour') >= 20 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  perform public.report_hit('report_more', 'sig:' || s.id::text);
  select * into s from public.report_signups where id = s.id for update;
  a := public.lead_addr(p->>'address'); tm := nullif(coalesce(p->>'timing', ''), '');
  if length(a) > 300 then raise exception 'That address is too long'; end if;
  if a <> '' and (length(a) < 5 or a !~ '[0-9]' or a !~ '[[:alpha:]]{2}') then raise exception 'Please add your street address, for example 12 Sample Street, Mornington'; end if;
  if tm is not null and tm not in ('soon', 'year', 'watching') then raise exception 'Please choose one'; end if;
  ow := nullif(coalesce(p->>'own', ''), ''); aw := nullif(coalesce(p->>'away', ''), '');
  if ow not in ('here', 'elsewhere', 'no') or aw not in ('yes', 'no') then raise exception 'Please choose one'; end if;
  if ow = 'here' then
    ow := 'in ' || coalesce((select e from unnest(public.report_text_entries((select x.rows from public.report_cache x where x.id = 1))
        || coalesce((select x.suburbs from public.report_texts x where x.signup_id = s.id and x.kind = 'sold'), '{}')) e where e = p->>'own_in' limit 1), 'Dunedin');
  end if;
  for i in 1 .. 8 loop
    begin
      select * into l from public.leads where id = s.lead_id for no key update nowait;
      perform 1 from public.lead_people y where y.lead_id = s.lead_id for no key update nowait;
      perform 1 from public.person_links x
       where (x.source = 'lead' and x.source_id = s.lead_id) or (x.source = 'lead_person' and x.source_id in (select y.id from public.lead_people y where y.lead_id = s.lead_id))
       for no key update of x nowait;
      perform 1 from public.crm_tasks x where x.lead_id = s.lead_id and x.done_at is null for no key update nowait;
      perform 1 from public.crm_profiles x where x.lead_id = s.lead_id for no key update nowait;
      c := null; hops := 0;
      select * into k from public.crm_contacts where id = s.contact_id for no key update nowait;
      if k.id is not null and k.archived_at is null then
        c := k;
      else
        while k.id is not null and k.archived_at is not null and hops < 5
          and coalesce(k.custom->>'joined_to', '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and (k.custom->>'joined_to')::uuid <> k.id loop
          select * into k from public.crm_contacts where id = (k.custom->>'joined_to')::uuid for no key update nowait;
          hops := hops + 1;
        end loop;
      end if;
      if l.contact_id is not null then perform 1 from public.crm_contacts where id = l.contact_id for key share nowait; end if;
      if l.property_id is not null then perform 1 from public.properties where id = l.property_id for key share nowait; end if;
      if a <> '' and s.address = '' and not pg_try_advisory_xact_lock(hashtext('lw1-address:' || lower(public.lead_addr(a)))) then
        raise exception using errcode = 'lock_not_available', message = 'The address is busy';
      end if;
      exit;
    exception when lock_not_available then
      if i = 8 then return jsonb_build_object('ok', false, 'reason', 'busy'); end if;   -- none of their answers kept: the page asks them to try again
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
  if c.id is null and k.id is not null and k.archived_at is null and k.id is distinct from s.contact_id
     and exists (select 1 from public.lead_people y where y.lead_id = l.id and y.contact_id = k.id)
     and public.report_signup_reach(s, k.id) then   -- 078: the proven email, or the proven mobile when there is no email
    c := k;
    update public.report_signups set contact_id = c.id where id = s.id returning * into s;
  end if;
  onlead := c.id is not null and exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = c.id);
  if coalesce(p->>'consent', '') = 'true' and not s.consent and public.report_signup_email(s) is not null then   -- 078: the update is an email, so never without one
    update public.report_signups set consent = true, consent_at = now(), consent_words = public.report_consent_words() where id = s.id returning * into s;
    select coalesce(bool_or(m.opted_out_at is not null), false), coalesce(bool_or(m.bounced_at is not null), false), coalesce(bool_or(m.contact_id = c.id), false)
      into mo, mb, onrec from public.crm_contact_methods m where m.kind = 'email' and m.value_norm = public.report_signup_email(s);   -- 078
    ask := 'Check with them.';
    if c.id is null then
      why := 'their record was joined or removed, so no one was changed';
    elsif not onlead then
      why := 'they are no longer one of the people on this lead, so no one was changed';
    elsif c.status = 'do_not_contact' then why := 'they are marked do not contact, so nothing was changed'; ask := 'Check who is using this email.';
    elsif coalesce(c.status, '') <> 'active' then
      why := 'their record is marked ' || coalesce(nullif(c.status, ''), 'not active') || ', so nothing was changed'; ask := 'Check who is using this email.';
    elsif not onrec then why := 'their email is no longer on their record, so nothing was changed'; ask := 'Check who is using this email.';
    elsif mo then why := 'their email was unsubscribed before, so nothing was changed';
    elsif mb then why := 'emails to them have bounced before, so nothing was changed';
    elsif c.marketing_consent = 'opted_out' then why := 'they had opted out before, so they are still opted out';
    elsif c.marketing_consent is distinct from 'opted_in' then
      update public.crm_contacts set marketing_consent = 'opted_in', consent_source = 'Dunedin sales report', consent_at = s.consent_at where id = c.id;
    end if;
    if why is not null then
      note := concat_ws(E'\n', note, pre || 'said "' || s.consent_words || '", but ' || why || '. ' || ask);
    end if;
    lines := lines || ' Said yes to your monthly market update.';
  end if;
  if ow is distinct from s.own_home and ow is not null then
    update public.report_signups set own_home = ow where id = s.id returning * into s;
    lines := lines || case ow when 'elsewhere' then ' Owns a home elsewhere in Dunedin.' when 'no' then ' Doesn''t own a home in Dunedin.' else ' Owns a home ' || ow || '.' end;
  end if;
  if aw is distinct from s.own_away and aw is not null then
    update public.report_signups set own_away = aw where id = s.id returning * into s;
    lines := lines || case aw when 'yes' then ' Owns a home outside Dunedin.' else ' Doesn''t own a home outside Dunedin.' end;
  end if;
  if a <> '' and s.address = '' then
    update public.report_signups set address = a where id = s.id;
    if l.id is null or l.kind <> 'buyer' or l.property_id is not null or l.status <> 'open' or l.connected_at is not null or not onlead then
      lines := lines || ' Their address: ' || a || '.';
      if l.id is not null and not onlead then
        note := concat_ws(E'\n', note, pre || 'gave the address ' || a || ', but ' || case when c.id is null then 'their record was joined or removed'
          else 'they are no longer one of the people on this lead' end || ', so no one was made its owner.');
      end if;
    else
      select x.property_id, x.made into pid, made from public.lead_property_for(a) x;
      select not profile_only into isfile from public.properties where id = pid;
      if made and not coalesce(isfile, true) and not public.property_is_removed(pid) then
        lines := lines || ' Their address: ' || a || '.';
        update public.leads set kind = 'seller', property_id = pid, place = case when coalesce(btrim(place), '') = '' then left(a, 300) else place end where id = l.id;
        update public.person_links set property_id = pid, role = case when contact_id = c.id then 'owner' else role end, updated_at = now() where source = 'lead' and source_id = l.id;
        update public.person_links set property_id = pid, updated_at = now() where source = 'lead_person' and source_id in (select id from public.lead_people where lead_id = l.id);
        update public.lead_people set part = 'owner' where lead_id = l.id and contact_id = c.id;
        insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source)
        values (c.id, pid, 'owner', true, current_date, 'lead')
        on conflict (contact_id, property_id, role) do update set is_current = case when x.source = 'lead' then true else x.is_current end,
          ended_on = case when x.source = 'lead' then null else x.ended_on end;
        update public.crm_tasks set property_id = pid where lead_id = l.id and done_at is null;
      elsif coalesce(isfile, true) or public.property_is_removed(pid) then
        lines := lines || ' Gave the address ' || a || ', already a property file or in Removed, so this lead was not joined to it.';
      else
        lines := lines || ' Gave the address ' || a || ', already on your leads.';
      end if;
    end if;
  elsif a <> '' and lower(a) <> lower(s.address) then
    lines := lines || ' Also gave the address ' || a || '.';
  end if;
  if tm is not null and tm is distinct from s.timing then
    update public.report_signups set timing = tm where id = s.id returning * into s;
    lines := lines || ' Thinking of moving: ' || case tm when 'soon' then 'in the next 6 months' when 'year' then 'in 6 to 12 months' else 'just keeping an eye on things' end || '.';
  end if;
  select * into l from public.leads where id = l.id;
  if l.kind = 'seller' and s.timing is not null and onlead and l.status = 'open' and l.became_file_at is null and l.connected_at is null then
    select id, contact_id into prof, profwho from public.crm_profiles where lead_id = l.id for no key update;   -- (seventh review) already held
    tf := case s.timing when 'soon' then 'Next 6 months' when 'year' then '6 to 12 months' else 'Keeping an eye on things' end;
    if prof is null then
      insert into public.crm_profiles (contact_id, profile_type, source, property_id, lead_id, timeframe, criteria) values (c.id, 'seller', 'sales_report', null, l.id, tf,
        jsonb_build_object('timeframe_by', 'sales_report', 'timeframe', tf));
    elsif profwho = c.id then
      update public.crm_profiles set timeframe = tf, criteria = coalesce(criteria, '{}'::jsonb) || jsonb_build_object('timeframe_by', 'sales_report', 'timeframe', tf)
       where id = prof and profile_type = 'seller'
         and (coalesce(btrim(timeframe), '') = '' or (criteria->>'timeframe_by' = 'sales_report' and timeframe = criteria->>'timeframe'));
    end if;
  end if;
  if coalesce(p->>'call', '') = 'true' then
    if not public.report_call_open(s) then   -- 078: asked for the first time, or again once the last ask is finished (068 took one ask ever)
      callnew := true;
      update public.report_signups set call_asked_at = now(), call_mailed_at = null, call_mail_error = null where id = s.id;   -- 078: the email about this ask, not the last one's
      lines := lines || ' Asked Tim to call them.';
    end if;
    stepok := l.status = 'open' and l.became_file_at is null;
    if stepok then
      select * into t from public.crm_tasks where lead_id = l.id and done_at is null for no key update;   -- (seventh review) already held
      if t.id is null then
        insert into public.crm_tasks (title, due_at, contact_id, property_id, source, lead_id) values ('Call them: they asked from the sales report', now(), l.contact_id,
          l.property_id, 'sales_report', l.id);
      elsif t.due_at is null or t.due_at > now() then
        update public.crm_tasks set due_at = now() where id = t.id;
      end if;
    end if;
  end if;
  if note is not null then
    update public.leads set notes = left(concat_ws(E'\n', nullif(notes, ''), note), 20000) where id = l.id;   -- a line for Tim in the lead's notes
  end if;
  if lines <> '' then
    update public.leads set said = left(btrim(said || ' ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon') || ':' || lines), 4000) where id = l.id;
  end if;
  update public.report_signups set more_at = now() where id = s.id returning * into s;
  return jsonb_build_object('ok', true, 'more', jsonb_build_object('address', s.address <> '', 'timing', s.timing, 'call', public.report_call_open(s),   -- 078
      'consent', s.consent, 'wants', s.wants_update,
      'own', case when s.own_home like 'in %' then 'here' else s.own_home end, 'away', s.own_away))   -- 079: which are answered, never the suburb
    || case when callnew then jsonb_build_object('call_new', true, 'id', s.id, 'lead_id', s.lead_id,
         'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id),
         'person', jsonb_build_object('name', s.first_name || ' ' || s.last_name, 'email', public.report_signup_email(s), 'mobile', s.mobile, 'via', s.via, 'way_in', s.way_in, 'tag', s.tag, 'mainly', s.mainly,
           'address', s.address, 'timing', s.timing, 'consent', s.consent, 'wants', s.wants_update,
           'step', stepok, 'connected', l.connected_at is not null)) else '{}'::jsonb end;   -- (fourth review) so Tim's email says what happened
end $function$;

create or replace function public.report_texts_page(s public.report_signups) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('texts', public.report_texts_state(s.id), 'suburbs', coalesce((select c.teaser->'suburbs' from public.report_cache c where c.id = 1), '{}'::jsonb), 'groups', public.report_groups(),
    'look', jsonb_build_object('contact', public.report_look()->'contact'),
    'more', jsonb_build_object('call', public.report_call_open(s), 'off', s.lead_id is null, 'email', public.report_signup_email(s) is not null,
      'own', case when s.own_home like 'in %' then 'here' else s.own_home end, 'away', s.own_away, 'address', s.address <> ''))   -- 079: which are answered, never the address or the suburb
$$;

CREATE OR REPLACE FUNCTION public.agent_report_signups(p_lead uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'first_name', s.first_name, 'last_name', s.last_name, 'email', public.report_signup_email(s), 'mobile', s.mobile, 'mainly', s.mainly,
      'wants_update', s.wants_update, 'consent', s.consent, 'consent_at', s.consent_at, 'consent_words', s.consent_words, 'via', s.via, 'way_in', s.way_in, 'tag', s.tag, 'created_at', s.created_at,
      'opened_at', s.opened_at, 'last_opened_at', s.last_opened_at, 'open_count', s.open_count, 'suburbs_viewed', to_jsonb(s.suburbs_viewed), 'address', s.address,
      'own_home', s.own_home, 'own_away', s.own_away,   -- 079
      'timing', s.timing, 'call_asked_at', s.call_asked_at, 'call_mailed_at', s.call_mailed_at, 'call_mail_error', s.call_mail_error,
      'dismissed_at', s.dismissed_at,
      'email_asked_at', case when s.email_proven_at is null then s.email_asked_at end)   -- 078: asked for the full report by email, not opened yet (the email itself is not shown until it is)
      || jsonb_build_object('relab_state', s.relab_state, 'relab_finds', s.relab_finds, 'relab_looked_at', s.relab_looked_at, 'relab_pick', s.relab_pick,
           'relab_ticked_at', s.relab_ticked_at, 'lives', public.report_lives_in(s, (select public.report_suburb_lib())))   -- 071: the texts follow (this line no longer closes the list)
      || jsonb_build_object('texts', (select case when t.id is not null or c.id is not null then jsonb_build_object('suburb', t.suburb, 'suburbs', to_jsonb(t.suburbs), 'status', t.status, 'mobile', t.mobile,   -- 071
           'asked_at', t.asked_at, 'checked_at', t.checked_at, 'stopped_at', t.stopped_at, 'stop_how', t.stop_how, 'consent_at', t.consent_at, 'consent_words', t.consent_words,   -- 071
           'number_stopped', public.text_stopped(t.mobile_e164),   -- 071 (review): the number asked to stop
           'stop_mark', case when t.status = 'stopped' then public.report_text_stop_mark(t.mobile_e164, t.stopped_at) end,   -- 078: the stop shown, for "Turn texts back on"
           'last_stop_at', case when t.status = 'stopped' then public.report_text_last_stop(t.mobile_e164, t.stopped_at) end,   -- 078: and when they last asked
           'texts_on', coalesce((select x.texts_on from public.offer_settings x limit 1), false),   -- 071 (third review): the off switch, so "on" says texting is off
           'held', public.report_texts_held(),   -- 071 (fourth review): texts held (replies starved, or not read cleanly lately), so "on" says texting is paused
           'call', case when c.id is not null then jsonb_build_object('mobile', c.mobile, 'status', c.status, 'asked_at', c.asked_at, 'checked_at', c.checked_at, 'stopped_at', c.stopped_at,   -- 071
             'stop_how', c.stop_how, 'number_stopped', public.text_stopped(c.mobile_e164), 'call_words', c.call_words, 'call_words_at', c.call_words_at) end,   -- 071 (second review)
           'sent', (select coalesce(jsonb_agg(jsonb_build_object('at', g.created_at, 'status', g.status, 'purpose', g.purpose, 'body', g.body, 'error', g.error) order by g.created_at desc), '[]'::jsonb)   -- 071
                      from (select * from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id in (t.id, c.id) order by g.created_at desc limit 5) g)) end   -- 071
           from (select 1) one left join public.report_texts t on t.signup_id = s.id and t.kind = 'sold' left join public.report_texts c on c.signup_id = s.id and c.kind = 'call'))   -- 071
      order by s.created_at), '[]'::jsonb)   -- 071
    from public.report_signups s where s.lead_id = p_lead);
end $function$;

  -- ── what it changes, and what it leaves ──
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all(three);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_after
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(three);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg_after from pg_trigger where not tgisinternal;
  select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) into pol_after from pg_policies x;
  select md5(coalesce(string_agg((to_jsonb(x) - array['own_home', 'own_away'])::text, '|' order by x.id), '')) into signups_after from public.report_signups x;
  select md5(coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.report_texts x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.text_log x), '')
    || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.leads x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.crm_contacts x), '')) into rows_after;
  out := out || 'no other function changed, none added: ' || (others_before = others_after) || '; the same three, with their owner, grants and security: ' || (meta_before = meta_after)
    || '; no trigger or policy changed: ' || (trg_before = trg_after and pol_before = pol_after) || '; two columns and no more: ' || ((select count(*) from information_schema.columns c where c.table_schema = 'public') = cols + 2)
    || '; every sign-up as it was, with neither answered: ' || (signups_before = signups_after and not exists (select 1 from public.report_signups where own_home is not null or own_away is not null))
    || '; requests, texts, leads and people untouched: ' || (rows_before = rows_after) || E';\n';

  -- ── room to work in: texting on, nothing counted against the day, two invented suburbs ──
  update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id;
  update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  delete from public.offer_hits where kind like 'report%';
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values
    ('Rbvale', today - 3, 612000, 'other', '21 Rbexample Street', 24, now() - interval '3 hours'), ('Rbhill', today - 5, 700000, 'other', '1 Rbhill Road', 10, now() - interval '3 hours');
  delete from public.report_cache where id = 1; perform public.report_cache_fresh();
  good := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint);
  -- five who signed up by text and have tapped their first link (their person and lead are made by the tap)
  for n in 1 .. 5 loop
    j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbask' || chr(96 + n), 'mobile', '029 9999 970' || n, 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-aq-net-' || n);
    perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-aq-' || n, null);
    j := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-aq-net-' || n); tks := tks || (j->>'token');
  end loop;
  out := out || 'the page is told neither is answered yet, and no address: ' || (j->'more' = '{"call": false, "off": false, "email": false, "own": null, "away": null, "address": false}'::jsonb) || E';\n';

  -- ── do they own a home ──
  tk := tks[1]; select * into s from public.report_signups where mobile_norm = '02999999701'; select * into l from public.leads where id = s.lead_id;
  select string_agg(to_jsonb(x)::text, '|' order by x.id) into steps from public.crm_tasks x where x.lead_id = l.id;
  select to_jsonb(x)::text into who from public.crm_contacts x where x.id = s.contact_id;
  j := public.report_public_more(tk, 'rb-aq-net-1', '{"own": "here", "own_in": "Rbvale"}');
  select * into s from public.report_signups where id = s.id; select * into l2 from public.leads where id = l.id;
  out := out || 'yes, in the suburb asked about: kept, one plain line in the lead''s words: ' || (j->>'ok' = 'true' and s.own_home = 'in Rbvale' and s.own_away is null and l2.said like l.said || ' %: Owns a home in Rbvale.' and l2.said !~ '\.\.') || '; ';
  out := out || 'its answer says answered, never the suburb: ' || (j->'more'->>'own' = 'here' and j->'more'->'away' = 'null'::jsonb and j->'more'->>'address' = 'false' and j::text !~ 'Rbvale' and not j ? 'call_new') || '; ';
  v := l2.said; j := public.report_public_more(tk, 'rb-aq-net-1', '{"own": "here", "own_in": "Rbvale"}');
  out := out || 'the same again: no second line: ' || (j->>'ok' = 'true' and (select said = v from public.leads where id = l.id)) || '; ';
  j := public.report_public_more(tk, 'rb-aq-net-1', '{"own": "elsewhere"}'); select said into v from public.leads where id = l.id;
  ok := j->'more'->>'own' = 'elsewhere' and v like l2.said || ' %: Owns a home elsewhere in Dunedin.' and (select own_home = 'elsewhere' from public.report_signups where id = s.id);
  j := public.report_public_more(tk, 'rb-aq-net-1', '{"own": "no"}');
  ok := ok and j->'more'->>'own' = 'no' and (select said like v || ' %: Doesn''t own a home in Dunedin.' from public.leads where id = l.id) and (select own_home = 'no' from public.report_signups where id = s.id);
  out := out || 'changed, twice: the last one kept, a line each time: ' || ok || '; ';
  select said into v from public.leads where id = l.id; j := public.report_public_more(tk, 'rb-aq-net-1', '{"away": "yes"}');
  ok := j->'more'->>'away' = 'yes' and j->'more'->>'own' = 'no' and (select said like v || ' %: Owns a home outside Dunedin.' from public.leads where id = l.id);
  j := public.report_public_more(tk, 'rb-aq-net-1', '{"away": "no"}');
  ok := ok and j->'more'->>'away' = 'no' and (select said like '%: Doesn''t own a home outside Dunedin.' from public.leads where id = l.id) and (select own_home = 'no' and own_away = 'no' from public.report_signups where id = s.id);
  out := out || 'somewhere else, yes then no: ' || ok || '; ';
  select * into l2 from public.leads where id = l.id;
  out := out || 'whatever they answered, only the lead''s words changed (its kind, status, place in the list and all else as it was), and no step or person did: ' || (to_jsonb(l2) - array['said', 'updated_at'] = to_jsonb(l) - array['said', 'updated_at']
    and l2.kind = 'buyer' and l2.status = 'open' and (select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.crm_tasks x where x.lead_id = l.id) is not distinct from steps
    and (select to_jsonb(x)::text from public.crm_contacts x where x.id = s.contact_id) = who) || E';\n';

  -- ── the suburb is the library's, or Dunedin ──
  tk := tks[2]; select * into s from public.report_signups where mobile_norm = '02999999702'; ok := true;
  for r in select * from (values ('{"own": "here", "own_in": "Rbhill"}'::jsonb, 'in Rbhill'), ('{"own": "here", "own_in": "Rbnowhere <b>"}', 'in Dunedin'), ('{"own": "here", "own_in": "Rbvale"}', 'in Rbvale'), ('{"own": "here"}', 'in Dunedin'),
      ('{"own": "elsewhere", "own_in": "Rbvale"}', 'elsewhere'), ('{"own": "here", "own_in": ["Rbvale"]}', 'in Dunedin'), ('{"own": "here", "own_in": null}', 'in Dunedin')) x(p, w) loop
    perform public.report_public_more(tk, 'rb-aq-net-2', r.p); ok := ok and (select own_home = r.w from public.report_signups where id = s.id);
  end loop;
  out := out || 'a suburb the library has is named, anything else is Dunedin, and what was typed is nowhere in the lead: ' || (ok and (select said like '%Owns a home in Dunedin.%' and said !~ 'nowhere|<b>|\[' from public.leads where id = s.lead_id)) || '; ';
  delete from public.report_cache where id = 1; perform public.report_public_more(tk, 'rb-aq-net-2', '{"own": "no"}');
  perform public.report_public_more(tk, 'rb-aq-net-2', '{"own": "here", "own_in": "Rbvale"}');
  out := out || 'with the report''s own copy missing, one they chose is still named, and the copy is not made here: ' || ((select own_home = 'in Rbvale' from public.report_signups where id = s.id) and not exists (select 1 from public.report_cache where id = 1)) || '; ';
  perform public.report_cache_fresh();
  out := out || 'a call asked for in the same breath is taken too, and the email to Tim is told nothing new: ' || (select x->>'call_new' = 'true' and x->'more'->>'own' = 'no' and not (x->'person') ? 'own_home' from public.report_public_more(tk, 'rb-aq-net-2', '{"own": "no", "call": "true"}') x) || E';\n';

  -- ── what can't be taken ──
  tk := tks[3]; select * into s from public.report_signups where mobile_norm = '02999999703'; select to_jsonb(x)::text into v from public.leads x where x.id = s.lead_id; ok := true;
  foreach j in array array['{"own": "maybe"}', '{"away": "maybe"}', '{"own": "in Rbvale"}', '{"own": "HERE"}', '{"own": "no", "away": "Yes"}', '{"own": ["no"]}', '{"own": true}']::jsonb[] loop
    begin perform public.report_public_more(tk, 'rb-aq-net-3', j); ok := false; exception when others then ok := ok and sqlerrm = 'Please choose one'; end;
  end loop;
  begin perform public.report_public_more(tk, 'rb-aq-net-3', '{"own": "here", "own_in": "Rbvale", "address": "Rbexample Street"}'); ok := false; exception when others then ok := ok and sqlerrm like 'Please add your street address, for example %'; end;
  out := out || 'an answer that isn''t one, or an address that can''t be taken beside one: said in plain words, nothing kept: ' || (ok and (select own_home is null and own_away is null and address = '' from public.report_signups where id = s.id) and (select to_jsonb(x)::text = v from public.leads x where x.id = s.lead_id)) || '; ';
  perform public.report_public_more(tk, 'rb-aq-net-3', '{"own": "", "away": null}');
  out := out || 'none given: nothing changes: ' || ((select own_home is null and own_away is null from public.report_signups where id = s.id) and (select to_jsonb(x)::text = v from public.leads x where x.id = s.lead_id)) || '; ';
  ok := true;
  foreach v in array array['yes', 'in ', 'in', '', 'in ' || repeat('a', 198)] loop
    begin update public.report_signups set own_home = v where id = s.id; ok := false; exception when check_violation then null; end;
  end loop;
  begin update public.report_signups set own_away = 'maybe' where id = s.id; ok := false; exception when check_violation then null; end;
  out := out || 'the table itself allows no other answer: ' || ok || '; ';
  out := out || 'a link that isn''t theirs: closed: ' || (public.report_public_more(repeat('A', 43), 'rb-aq-net-3', '{"own": "no"}')->>'reason' = 'closed') || '; ';
  -- (Tim has deleted their lead since: there is nowhere to keep an answer, and their page goes straight to the email)
  update public.report_signups set lead_id = null where id = s.id;
  out := out || 'their lead gone: closed, nothing kept: ' || (public.report_public_more(tk, 'rb-aq-net-3', '{"own": "no"}')->>'reason' = 'closed' and (select own_home is null from public.report_signups where id = s.id)) || E';\n';

  -- ── the address goes the way it always has ──
  tk := tks[4]; select * into s from public.report_signups where mobile_norm = '02999999704'; perform public.report_public_more(tk, 'rb-aq-net-4', '{"own": "no"}');
  j := public.report_public_more(tk, 'rb-aq-net-4', '{"own": "here", "own_in": "Rbvale", "address": "12 Rbkept Street, Rbvale"}'); select * into l from public.leads where id = s.lead_id;
  out := out || 'an answer that didn''t save the first time, sent with the address: both kept, in order: ' || (j->>'ok' = 'true' and j->'more'->>'own' = 'here' and j->'more'->>'address' = 'true' and l.said like '%: Owns a home in Rbvale. Their address: 12 Rbkept Street, Rbvale.') || '; ';
  out := out || '068''s own path: a seller lead at the new place, theirs: ' || (l.kind = 'seller' and l.status = 'open' and l.property_id is not null and exists (select 1 from public.crm_property_links x where x.contact_id = s.contact_id and x.property_id = l.property_id and x.role = 'owner' and x.source = 'lead' and x.is_current)) || '; ';
  out := out || 'no answer holds the address: ' || (j::text !~ 'Rbkept') || '; ';
  -- the page the texts open, and the report asked for, say what is answered and never what
  select x into j from public.report_signups y, public.report_texts_page(y) x where y.id = s.id; j2 := public.report_public_report(tk, 'rb-aq-net-4');
  out := out || 'the texts'' own pages are told it is answered, never the address or the suburb: ' || (j->'more' = '{"call": false, "off": false, "email": false, "own": "here", "away": null, "address": true}'::jsonb and j2->>'limited' = 'true' and j2->'more' = j->'more' and j::text !~ 'Rbkept' and j2::text !~ 'Rbkept'
    and (select array_agg(k order by k) from jsonb_object_keys(j->'more') k) = array['address', 'away', 'call', 'email', 'off', 'own']) || E';\n';

  -- ── Tim's lead page ──
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_report_signups(s.lead_id)->0; j2 := public.agent_report_signups((select lead_id from public.report_signups where mobile_norm = '02999999701'))->0;
  out := out || 'Tim''s lead page is given both, and neither when not asked: ' || (j->>'own_home' = 'in Rbvale' and j->'own_away' = 'null'::jsonb and j->>'address' = '12 Rbkept Street, Rbvale' and j2->>'own_home' = 'no' and j2->>'own_away' = 'no'
    and (select x->'own_home' = 'null'::jsonb and x->'own_away' = 'null'::jsonb from (select public.agent_report_signups((select lead_id from public.report_signups where mobile_norm = '02999999705'))->0 x) y)) || '; ';
  perform set_config('request.jwt.claims', '', true); ok := false;
  begin perform public.agent_report_signups(s.lead_id); exception when others then ok := sqlerrm = 'Agent only'; end;
  out := out || 'only Tim''s: ' || ok || '; ';
  -- a lead he has closed, or made his own: the answer is in its words, and it stays as he left it
  tk := tks[5]; select * into s from public.report_signups where mobile_norm = '02999999705'; update public.leads set status = 'closed', closed_reason = 'other', closed_at = now(), said = 'Tim wrote this.' where id = s.lead_id; select * into l from public.leads where id = s.lead_id;
  perform public.report_public_more(tk, 'rb-aq-net-5', '{"own": "elsewhere"}'); select * into l2 from public.leads where id = l.id;
  out := out || 'a lead he has closed stays closed, with the line after his own words: ' || (l2.said like 'Tim wrote this. %: Owns a home elsewhere in Dunedin.' and to_jsonb(l2) - array['said', 'updated_at'] = to_jsonb(l) - array['said', 'updated_at']) || '; ';
  
  insert into public.offer_hits (kind, net) select 'report_more', 'sig:' || s.id::text from generate_series(1, 20);
  out := out || '068''s limit of 20 an hour still holds: ' || (public.report_public_more(tk, 'rb-aq-net-5', '{"own": "no"}')->>'reason' = 'busy_network' and (select own_home = 'elsewhere' from public.report_signups where id = s.id)) || E';\n';

  -- ── quick with thousands ──
  delete from public.offer_hits where kind like 'report%'; tk := tks[1];
  if (select count(*) from public.market_sales) < 2000 then
    insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) select 'Rbtown ' || (x % 60), today - (x % 300), 500000 + x, 'other', x || ' Rbmany Street', 9, now() - interval '3 hours' from generate_series(1, 2500) x;
  end if;
  delete from public.report_cache where id = 1; perform public.report_cache_fresh();
  insert into public.report_signups (token_hash, first_name, last_name, mobile, mobile_norm, via, way_in, net_hash, last_sent_at)
    select encode(extensions.digest('rb-aq-' || x, 'sha256'), 'hex'), 'Rbtest', 'Rbthousand', '02977' || (10000 + x), '02977' || (10000 + x), 'online', 'texts_page', repeat('b', 64), now() from generate_series(1, 3000) x;
  -- a call comes on a connection of its own: without this it would reuse the plans made above for a table of a few rows
  discard plans;
  t0 := clock_timestamp(); j := public.report_public_more(tk, 'rb-aq-net-1', '{"own": "here", "own_in": "Rbhill"}');
  out := out || 'one answer among 3,000 sign-ups, with thousands of sales, under a second: ' || (j->>'ok' = 'true' and (select own_home = 'in Rbhill' from public.report_signups where mobile_norm = '02999999701') and clock_timestamp() - t0 < interval '1 second') || ' (' || round(extract(epoch from clock_timestamp() - t0)::numeric, 2) || 's);';

  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' or out is null then 'PROBLEMS: ' || coalesce((select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g'))::text, 'a check gave no answer') else 'all checks passed' end || E'\n' || coalesce(out, '');
  raise exception 'ROLLBACK %', out;
end $t$;
