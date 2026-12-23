-- Rollback test for migration 077 (tests/texts-suburbs-rollback.js puts the migration inside the block). One statement applies it, runs
-- the checks and then raises, which undoes it all: nothing is kept. Lower case reads as expected; CAPITALS or "false" mean something was
-- wrong; the first line counts them. Everything it adds is invented (people named Rbtest, emails at example.com, suburbs Rbvale, Rbhill
-- and Rbdale, mobiles 029 9999 96xx). It turns texting on inside the block only. Nothing is texted or emailed: the database only hands
-- texts to the door, which never sees these. It prints true or false only.
do $t$
declare out text := ''; j jsonb; j2 jsonb; ok boolean; v text; body text; code text; code2 text; good text; tka text; tkb text; tkc text; tkd text; sa uuid; sb uuid; la uuid; r record; q public.report_texts; b public.report_texts;
  today date := (now() at time zone 'Pacific/Auckland')::date; other text;
  six text[] := array['agent_report_signups', 'report_public_text_open', 'report_public_texts', 'report_texts_ask', 'report_texts_run', 'report_texts_state'];
  fresh text[] := array['report_text_subs_all', 'report_text_hit', 'report_text_names', 'report_text_confirm', 'report_text_sales'];
  link text := 'https://packages.dunnerstunner.co.nz/sales-report/?s=abcdefghijkl'; tail text := ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';
  ents text[]; others_before text; others_after text; t0 timestamptz; sc uuid; sd uuid; meta_before text; meta_after text; tab_before text; tab_after text; log_before text; log_after text; counts_before text; counts_after text;
begin
  -- the six, and the one dropped, must be exactly the bodies 077 was written from: stop at once if not
  if exists (select 1 from (values ('agent_report_signups', 'b533e047f82e83d3916d17c84667ada5'), ('report_public_text_open', '6fdc41affd18f991432346aadc418fd3'), ('report_public_texts', '61d5e5c86898bddf79dbf2d81bfcb44c'), ('report_texts_ask', '6ae4cc7e1479d7b22e8cae416011c63a'), ('report_texts_run', 'd6a0bc2743c53c3741a17183381f0c3f'), ('report_texts_state', '8c53bd2c6950b3a30991160a0f968fcd'), ('report_text_sold', 'ae3a7afd1f725a21c0aa8245a4109c64')) x(n, m)
      where (select string_agg(md5(p.prosrc), ',') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = x.n) is distinct from x.m) then
    raise exception 'STOPPED: one of the functions is not the body 077 was written from, so nothing was run'; end if;
  if exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(fresh)) then raise exception 'STOPPED: 077 is here already'; end if;
  -- requests as 071 left them, one of each kind, so the change is seen over rows that are there
  good := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint);
  for r in select n, s, k from (values (1, 'checked', 'sold'), (2, 'stopped', 'sold'), (3, 'waiting', 'call')) x(n, s, k) loop
    j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbbefore', 'email', 'rb-ts-old' || r.n || '@example.com', 'stamp', good), 'rb-ts-net-o' || r.n);
    insert into public.report_texts (signup_id, kind, suburb, mobile, mobile_e164, status, checked_at, stopped_at, stop_how, consent_words, consent_at, updated_at)
    values ((j->>'id')::uuid, r.k, case when r.k = 'sold' then 'Rbvale' end, '029 9999 961' || r.n, '+64299999961' || r.n, r.s, case when r.s = 'checked' then now() - interval '1 day' end, case when r.s = 'stopped' then now() end, case when r.s = 'stopped' then 'page' end,
      case when r.k = 'sold' then 'Rb words' end, case when r.k = 'sold' then now() - interval '1 day' end, now() - interval '1 day');
    if r.n = 1 then sc := (j->>'id')::uuid; tkc := j->>'token'; perform public.report_public_report(tkc, 'rb-ts-net-o1'); end if;
  end loop;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all(six || 'report_text_sold'::text);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_before
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(six);
  select md5(coalesce(string_agg((to_jsonb(t) - 'suburbs' - 'updated_at')::text, '|' order by t.id), '')) into tab_before from public.report_texts t;
  select md5(coalesce(string_agg((to_jsonb(t) - 'lands' - 'sale_ids')::text, '|' order by t.id), '')) into log_before from public.text_log t;

  alter table public.report_texts add column if not exists suburbs text[];
update public.report_texts set suburbs = array[suburb] where suburb is not null and suburbs[1] is distinct from suburb;
alter table public.report_texts drop constraint report_texts_suburb_check;
alter table public.report_texts add constraint report_texts_suburb_check check (length(suburb) between 1 and 120);
alter table public.report_texts drop constraint if exists report_texts_suburbs_check;
alter table public.report_texts add constraint report_texts_suburbs_check
  check ((suburb is null) = (suburbs is null) and (suburbs is null or (cardinality(suburbs) between 1 and 200 and suburbs[1] = suburb and array_position(suburbs, null) is null)));
alter table public.text_log add column if not exists lands text check (length(lands) between 1 and 120);   -- 120: the longest an area's name can be
alter table public.text_log add column if not exists sale_ids uuid[];   -- (second review) the sales a sale text covered

create or replace function public.report_text_subs_all(p_entries text[]) returns text[] language sql stable security definer set search_path = public as $$
  with g as materialized (select x->>'name' nm, x->'suburbs' ss from jsonb_array_elements(public.report_groups()) x)
  select coalesce(array_agg(distinct z), '{}') from unnest(p_entries) y,
    lateral jsonb_array_elements_text(coalesce((select g.ss from g where g.nm = y limit 1), jsonb_build_array(y))) z
$$;
create or replace function public.report_text_hit(p_entries text[], p_sales jsonb) returns text[] language sql stable security definer set search_path = public as $$
  with g as materialized (select x->>'name' nm, x->'suburbs' ss from jsonb_array_elements(public.report_groups()) x),
       s as materialized (select distinct e->>2 sub from jsonb_array_elements(coalesce(p_sales, '[]'::jsonb)) e)
  select coalesce(array_agg(u.y order by u.o), '{}') from unnest(p_entries) with ordinality u(y, o)
   where exists (select 1 from s where coalesce((select g.ss from g where g.nm = u.y limit 1), jsonb_build_array(u.y)) ? s.sub)
$$;
create or replace function public.report_text_names(p_entries text[]) returns text language plpgsql stable set search_path = public as $$
declare n int := coalesce(cardinality(p_entries), 0); a text[]; t text;
begin
  if n = 0 then return ''; end if;
  select array_agg(left(public.report_text_gsm(x), 60) order by o) into a from unnest(p_entries) with ordinality u(x, o);
  if n = 1 then return a[1]; end if;
  t := case n when 2 then a[1] || ' and ' || a[2] when 3 then a[1] || ', ' || a[2] || ' and ' || a[3] else a[1] || ', ' || a[2] || ' and ' || (n - 2) || ' more' end;
  if length(t) > 100 and n = 3 then t := a[1] || ', ' || a[2] || ' and 1 more'; end if;
  if length(t) > 100 then t := a[1] || ' and ' || (n - 1) || ' more'; end if;
  return t;
end $$;
create or replace function public.report_text_confirm(p_entries text[], p_link text) returns text language sql stable set search_path = public as $$
  select 'You''re signed up for home sale texts in ' || public.report_text_names(p_entries) || '. Tap to confirm: ' || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.'
$$;
create or replace function public.report_text_sales(p_entries text[], p_sales jsonb, p_link text) returns text language plpgsql stable set search_path = public as $$
declare n int := jsonb_array_length(coalesce(p_sales, '[]'::jsonb)); hit text[] := public.report_text_hit(p_entries, p_sales); en text; many boolean;
  tail text; t text; k int; ad text[] := '{}';
begin
  if n = 0 then raise exception 'No sale to text'; end if;
  if cardinality(hit) = 0 then hit := p_entries; end if;
  en := public.report_text_names(hit);
  many := cardinality(public.report_text_subs_all(hit)) > 1;   -- more than one suburb named: each address says which
  tail := ' See the price' || case when n > 1 then 's' else '' end || ' in your sales report: ' || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';
  for i in 0 .. least(n, 2) - 1 loop
    ad := ad || left(public.report_text_gsm(p_sales->i->>1 || case when many then ', ' || (p_sales->i->>2) else '' end), 40);
  end loop;
  if n = 1 then return 'Just sold in ' || en || ': ' || ad[1] || '.' || tail; end if;
  for k in reverse 2 .. 0 loop
    t := n || ' homes just sold in ' || en || case when k = 0 then '.' else ': ' || array_to_string(ad[1:k], '; ') || case when n > k then ' and ' || (n - k) || ' more.' else '.' end end;
    exit when length(t || tail) <= 306;
  end loop;
  return t || tail;
end $$;
drop function if exists public.report_text_sold(text, jsonb, text, boolean);

create or replace function public.report_texts_ask() returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('heading', 'Know the moment a home sells near you', 'line', 'A short text when a home sells in the suburbs you choose, with a link to see it in your report.',
    'button', 'Text me when a home sells',
    'words', 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in the suburbs you choose. Reply STOP to end, free.',
    'call_words', 'We''ll text you to confirm. Reply STOP to end.')   -- (review) under the mobile field of "Ask Tim to call me", kept with the call
$$;

create or replace function public.report_texts_state(p_signup uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('on', coalesce((select texts_on from public.offer_settings limit 1), false) and not public.report_texts_held(), 'ask', public.report_texts_ask(),
    'state', case when r.id is null then 'none' when r.status = 'stopped' then 'stopped' when r.status = 'unchecked' then 'none'
      when r.status = 'checked' then 'on' else 'waiting' end,
    'unchecked', coalesce(r.status = 'unchecked', false), 'suburb', r.suburb, 'suburbs', to_jsonb(r.suburbs), 'mobile', coalesce(r.mobile, c.mobile, s.mobile), 'checked', coalesce(r.checked_at is not null and r.status <> 'stopped', false),
    'texted', coalesce((select true from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = r.id and g.to_norm = r.mobile_e164 and g.purpose = 'report_first'
      and g.status <> 'failed' limit 1), false),
    'number_stopped', coalesce(public.text_stopped(r.mobile_e164), false),   -- (review) their number asked us to stop (a STOP reply, or Tim)
    'call_mobile', coalesce((select x.mobile from public.report_texts x where x.signup_id = s.id and x.checked_at is not null order by x.checked_at desc limit 1), c.mobile, r.mobile, s.mobile),
    'call_checked', exists (select 1 from public.report_texts x where x.signup_id = s.id and x.checked_at is not null))
    from public.report_signups s left join public.report_texts r on r.signup_id = s.id and r.kind = 'sold' left join public.report_texts c on c.signup_id = s.id and c.kind = 'call'
   where s.id = p_signup
$$;

create or replace function public.report_public_texts(p_token text, p_net text, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.report_signups; r public.report_texts; c public.report_texts; e164 text; mo text; ent text; on_ boolean; rows_ jsonb; code text; body text; snd jsonb; cap jsonb;
  newnum boolean; owed boolean; again boolean; first_ boolean; fname text; w jsonb := public.report_texts_ask(); nhits int; pv text;
  proven boolean; recent boolean;   -- (third review)
  ents text[];   -- 077: every suburb they chose, in their order
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  s := public.report_by_token(p_token);
  if s.id is null or s.opened_at is null then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  perform 1 from public.report_signups where id = s.id for update;
  perform pg_advisory_xact_lock(hashtext('report-texts:' || s.id::text));
  select * into r from public.report_texts where signup_id = s.id and kind = 'sold' for update;
  select * into c from public.report_texts where signup_id = s.id and kind = 'call' for update;
  on_ := coalesce((select texts_on from public.offer_settings limit 1), false) and not public.report_texts_held();   -- (third review) held: as off
  if coalesce(p->>'stop', '') = 'true' then
    if r.id is not null and r.status <> 'stopped' then
      update public.report_texts set status = 'stopped', stopped_at = now(), stop_how = 'page', pending_to = null where id = r.id;
    end if;
    return jsonb_build_object('ok', true, 'texts', public.report_texts_state(s.id), 'send', null);
  end if;
  mo := btrim(coalesce(p->>'mobile', ''));
  if coalesce(p->>'call', '') = 'true' then
    if mo = '' then
      select x.mobile into pv from public.report_texts x where x.signup_id = s.id and x.checked_at is not null order by x.checked_at desc limit 1;
      if pv is not null then return jsonb_build_object('ok', true, 'mobile', pv, 'checked', true, 'send', null); end if;
      return jsonb_build_object('ok', true, 'mobile', coalesce(c.mobile, r.mobile, s.mobile), 'checked', case when c.id is not null or r.id is not null then false end, 'send', null);
    end if;
    e164 := public.report_text_e164(mo);
    if e164 is null or length(mo) > 20 then raise exception 'Please check your mobile number (a New Zealand mobile, for example 021 123 4567)'; end if;
    select x.mobile into pv from public.report_texts x where x.signup_id = s.id and x.mobile_e164 = e164 and x.checked_at is not null order by x.checked_at desc limit 1;
    if pv is null and public.report_text_proven_by(s.id, e164) then pv := mo; end if;   -- (third review) proven by an earlier link of theirs
    if pv is not null then return jsonb_build_object('ok', true, 'mobile', pv, 'checked', true, 'send', null); end if;   -- already proven: nothing sent
    nhits := public.offer_hit_count('report_texts', 'sig:' || s.id::text, null, interval '1 day');   -- (review) counted toward the 3 a day
    perform public.report_hit('report_texts', 'sig:' || s.id::text);
    if c.id is null then
      insert into public.report_texts (signup_id, kind, suburb, mobile, mobile_e164, status) values (s.id, 'call', null, mo, e164, 'waiting') returning * into c;
    elsif c.mobile_e164 <> e164 then
      update public.report_texts set mobile = mo, mobile_e164 = e164, asked_at = now(), checked_at = null, proven_at = null, pending_to = null,
        status = 'waiting', stopped_at = null, stop_how = null,
        call_words = null, call_words_at = null   -- (third review) the words went with the old number's text
       where id = c.id returning * into c;
    end if;
    if on_ and coalesce(p->>'ready', '') <> 'false' and c.status in ('waiting', 'unchecked') and nhits < 3 and not public.text_stopped(e164)   -- 071 (third review): ready
       and not exists (select 1 from public.text_log x join public.report_texts o on o.id = x.ref_id where x.ref_kind = 'report_texts' and o.signup_id = s.id and x.to_norm = e164
                         and x.purpose in ('report_first', 'report_call') and x.status <> 'failed')
       and not exists (select 1 from public.text_log x where x.to_norm = e164 and x.purpose in ('report_first', 'report_call') and x.status <> 'failed' and x.created_at > now() - interval '1 day') then
      cap := public.report_text_cap();
      if cap is null then
        code := public.report_text_code();
        fname := public.report_text_gsm(s.first_name);
        fname := case when fname = '' or fname ~ '\.[A-Za-z]' or length(fname) > 20 then '' else ' ' || fname end;
        snd := public.report_text_queue(c.id, e164, 'Thanks' || fname || '. Tim McGuire, McGuire Real Estate, will call you on this number soon. Your report: ' || public.report_text_link(code) || ' Reply STOP to end.',
          'report_call', code, null);
        update public.report_texts set call_words = w->>'call_words', call_words_at = now() where id = c.id returning * into c;
      end if;
    end if;
    return jsonb_build_object('ok', true, 'mobile', c.mobile, 'checked', false, 'send', snd) || coalesce(cap, '{}'::jsonb);
  end if;
  if not on_ then return jsonb_build_object('ok', false, 'reason', 'off'); end if;
  if public.offer_hit_count('report_texts', 'sig:' || s.id::text, null, interval '1 day') >= 3 then return jsonb_build_object('ok', false, 'reason', 'too_many_texts'); end if;
  if mo = '' and r.id is not null then mo := r.mobile; end if;
  e164 := public.report_text_e164(mo);
  if e164 is null or length(mo) > 20 then raise exception 'Please check your mobile number (a New Zealand mobile, for example 021 123 4567)'; end if;
  if public.text_stopped(e164) then return jsonb_build_object('ok', false, 'reason', 'number_stopped'); end if;   -- (review) for good, from any sign-up
  perform public.report_cache_fresh();
  select c2.rows into rows_ from public.report_cache c2 where c2.id = 1;
  if jsonb_typeof(p->'suburbs') = 'array' then
    if jsonb_array_length(p->'suburbs') > 200 then raise exception 'Please choose a suburb from the list'; end if;
    select array_agg(q.v order by q.o) into ents from (select btrim(x.v) v, min(x.o) o from jsonb_array_elements_text(p->'suburbs') with ordinality x(v, o) group by 1) q;
  else
    ents := array[btrim(coalesce(p->>'suburb', ''))];
  end if;
  if coalesce(cardinality(ents), 0) = 0 or not (ents <@ (public.report_text_entries(rows_) || coalesce(r.suburbs, '{}'))) or array_position(ents, null) is not null then raise exception 'Please choose a suburb from the list'; end if;
  ent := ents[1];
  newnum := r.id is null or r.mobile_e164 <> e164;
  proven := (not newnum and r.checked_at is not null) or public.report_text_proven_by(s.id, e164);
  recent := r.id is not null and exists (select 1 from public.text_log x where x.ref_kind = 'report_texts' and x.ref_id = r.id and x.to_norm = e164
    and x.purpose = 'report_first' and x.status <> 'failed' and x.created_at > now() - interval '30 days');
  owed := newnum or r.status in ('stopped', 'unchecked') or (r.status = 'waiting' and not recent);
  again := owed and not proven and recent;
  first_ := owed and not proven and not recent;
  if first_ then
    if exists (select 1 from public.text_log x where x.to_norm = e164 and x.purpose in ('report_first', 'report_call') and x.status <> 'failed' and x.created_at > now() - interval '1 day') then
      return jsonb_build_object('ok', false, 'reason', 'texted_today');
    end if;
    cap := public.report_text_cap();
    if cap is not null then return jsonb_build_object('ok', false, 'reason', 'busy_texts') || cap; end if;
  end if;
  perform public.report_hit('report_texts', 'sig:' || s.id::text);
  if r.id is null then
    insert into public.report_texts (signup_id, kind, suburb, suburbs, mobile, mobile_e164, status, checked_at, consent_words, consent_at, seen_to)
    values (s.id, 'sold', ent, ents, mo, e164, case when proven then 'checked' else 'waiting' end, case when proven then now() end, w->>'words', now(), now()) returning * into r;   -- (third review) proven
  elsif newnum then
    update public.report_texts set suburb = ent, suburbs = ents, mobile = mo, mobile_e164 = e164, status = case when proven then 'checked' else 'waiting' end, asked_at = now(),   -- (third review) proven
      checked_at = case when proven then now() end, proven_at = null,   -- (third review) proven
      stopped_at = null, stop_how = null, consent_words = w->>'words', consent_at = now(), seen_to = now(), pending_to = null where id = r.id returning * into r;
  elsif owed then
    update public.report_texts set suburb = ent, suburbs = ents, status = case when proven then 'checked' else 'waiting' end,   -- (third review) proven
      checked_at = case when proven then coalesce(checked_at, now()) end, proven_at = case when proven then proven_at end,   -- (third review)
      asked_at = case when proven then asked_at else now() end, stopped_at = null, stop_how = null, consent_words = w->>'words', consent_at = now(),
      seen_to = now(), pending_to = null where id = r.id returning * into r;
  else
    update public.report_texts set suburb = ent, suburbs = ents, consent_words = case when ents <@ suburbs then consent_words else w->>'words' end,
      consent_at = case when ents <@ suburbs then consent_at else now() end where id = r.id returning * into r;
  end if;
  if first_ then
    code := public.report_text_code();
    snd := public.report_text_queue(r.id, e164, public.report_text_confirm(ents, public.report_text_link(code)), 'report_first', code, null);
    update public.text_log set lands = ent where id = (snd->>'log_id')::uuid;
  end if;
  return jsonb_build_object('ok', true, 'texts', public.report_texts_state(s.id), 'send', snd, 'already_texted', again and r.status = 'waiting');
end $$;

create or replace function public.report_public_text_open(p_code text, p_net text) returns jsonb language plpgsql security definer set search_path = public as $$
declare n text := public.offer_net(p_net); g public.text_log; r public.report_texts; s public.report_signups;
begin
  if public.offer_hit_count('report_text_open', n, null, interval '1 hour') >= 60 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  if coalesce(p_code, '') ~ '^[A-Za-z0-9_-]{12}$' then
    select * into g from public.text_log where code_hash = encode(extensions.digest(p_code, 'sha256'), 'hex') and ref_kind = 'report_texts' and status <> 'failed'
       and created_at > now() - interval '30 days';
  end if;
  if g.id is not null then select * into r from public.report_texts where id = g.ref_id; end if;
  if r.id is not null and (g.to_norm is distinct from r.mobile_e164 or r.status = 'stopped' or public.text_stopped(r.mobile_e164)) then r := null; end if;   -- (review)
  if r.id is not null then select * into s from public.report_signups where id = r.signup_id; end if;
  if s.id is null then
    if public.offer_hit_count('report_bad', n, null, interval '1 hour') < 30 then perform public.report_hit('report_bad', n); end if;
    return jsonb_build_object('ok', false, 'reason', 'closed');
  end if;
  perform public.report_hit('report_text_open', n);
  perform 1 from public.report_signups where id = s.id for update;
  perform pg_advisory_xact_lock(hashtext('report-texts:' || s.id::text));
  select * into r from public.report_texts where id = r.id for update;
  if g.to_norm is distinct from r.mobile_e164 or r.status = 'stopped' then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  if g.to_norm = r.mobile_e164 and r.status in ('waiting', 'unchecked') then
    update public.report_texts set status = 'checked', checked_at = coalesce(checked_at, now()) where id = r.id returning * into r;
  end if;
  update public.text_log set opened_at = coalesce(opened_at, now()) where id = g.id;   -- (third review) the number proven by this text, kept for good
  if r.checked_at is not null and r.proven_at is null and g.to_norm = r.mobile_e164 then
    for i in 1 .. 8 loop
      begin
        perform public.report_text_proven(r.id);
        exit;
      exception when lock_not_available then
        if i = 8 then exit; end if;
      end;
      perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
    end loop;
  end if;
  return jsonb_build_object('ok', true, 'token', public.report_token(s.id), 'suburb', g.lands);   -- 077: the suburb the text was about, for the page to open on
end $$;

create or replace function public.report_texts_run() returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.report_texts; rows_ jsonb; built timestamptz; sales jsonb; code text; out jsonb := '[]'::jsonb; cap jsonb; tell jsonb; nproven int := 0; nunchecked int;
  snd jsonb; subs text[];   -- 077
begin
  if not coalesce((select texts_on from public.offer_settings limit 1), false) then return jsonb_build_object('on', false, 'texts', '[]'::jsonb); end if;
  update public.report_texts set status = 'unchecked' where id in (select id from public.report_texts where status = 'waiting' and asked_at < now() - interval '7 days'
    for update skip locked);
  get diagnostics nunchecked = row_count;
  update public.text_log set status = 'unknown', error = 'No answer from the sender within an hour: it may have gone'   -- (review)
   where id in (select id from public.text_log where status = 'queued' and created_at < now() - interval '1 hour' for update skip locked);   -- (fourth review) skip locked
  update public.report_texts x set seen_to = greatest(x.seen_to, x.pending_to), last_text_at = coalesce(x.last_text_at, now()), pending_to = null   -- (review) as if it went
   where x.id in (select id from public.report_texts where pending_to is not null for update skip locked)   -- (fourth review) skip locked
     and not exists (select 1 from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = x.id and g.status = 'queued');
  for r in select * from public.report_texts where status = 'checked' and proven_at is null loop
    begin
      if public.report_text_proven(r.id) then nproven := nproven + 1; end if;
    exception when lock_not_available then null;   -- Tim is on that lead, or the link is being opened, just now: tomorrow's run tries again
    end;
  end loop;
  if public.report_texts_held() then
    return jsonb_build_object('on', true, 'held', true, 'hold', public.report_texts_hold(), 'texts', '[]'::jsonb, 'unchecked', nunchecked, 'proven', nproven)
      || case when public.report_texts_hold() = 'stale' then jsonb_build_object('stale', public.report_texts_stale_tell()) else '{}'::jsonb end;
  end if;
  perform public.report_cache_fresh();
  select c.rows, c.built_at into rows_, built from public.report_cache c where c.id = 1;
  for r in select * from public.report_texts where kind = 'sold' and status = 'checked' and suburb is not null and pending_to is null   -- (second review) never a call's row
      and (last_text_at is null or last_text_at < now() - interval '20 hours') order by coalesce(last_text_at, '-infinity'), checked_at, id for update skip locked loop
    if public.text_stopped(r.mobile_e164) then continue; end if;   -- (review) that number asked us to stop
    if exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and g.created_at > now() - interval '20 hours') then continue; end if;
    subs := public.report_text_subs_all(r.suburbs);   -- 077 (review): every suburb they chose, worked out once (in the query below it ran again for every sale)
    select coalesce(jsonb_agg(q.e order by (q.e->>3) desc, q.e->>1), '[]'::jsonb) into sales from (
      select e from jsonb_array_elements(coalesce(rows_, '[]'::jsonb)) e join public.market_sales m on m.id = (e->>0)::uuid
       where e->>2 = any (subs) and   -- 077: every suburb they chose, in the one text
             m.created_at > r.seen_to and m.created_at <= built
             and not exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and m.id = any (g.sale_ids))) q;
    if jsonb_array_length(sales) = 0 then
      update public.report_texts set seen_to = greatest(seen_to, built) where id = r.id;
      continue;
    end if;
    cap := public.report_text_cap();
    if cap is not null then tell := cap; exit; end if;
    code := public.report_text_code();
    snd := public.report_text_queue(r.id, r.mobile_e164, public.report_text_sales(r.suburbs, sales, public.report_text_link(code)), 'report_sold', code, built);   -- 077: no price
    update public.text_log set sale_ids = array(select (e->>0)::uuid from jsonb_array_elements(sales) e),   -- 077 (second review)
      lands = (public.report_text_hit(r.suburbs, jsonb_build_array(sales->0)))[1] where id = (snd->>'log_id')::uuid;   -- 077: the newest sale's suburb
    out := out || snd;
  end loop;
  return jsonb_build_object('on', true, 'texts', out, 'unchecked', nunchecked, 'proven', nproven) || coalesce(tell, '{}'::jsonb);
end $$;

create or replace function public.agent_report_signups(p_lead uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'first_name', s.first_name, 'last_name', s.last_name, 'email', s.email, 'mobile', s.mobile, 'mainly', s.mainly,
      'wants_update', s.wants_update, 'consent', s.consent, 'consent_at', s.consent_at, 'consent_words', s.consent_words, 'via', s.via, 'tag', s.tag, 'created_at', s.created_at,
      'opened_at', s.opened_at, 'last_opened_at', s.last_opened_at, 'open_count', s.open_count, 'suburbs_viewed', to_jsonb(s.suburbs_viewed), 'address', s.address,
      'timing', s.timing, 'call_asked_at', s.call_asked_at, 'call_mailed_at', s.call_mailed_at, 'call_mail_error', s.call_mail_error,
      'dismissed_at', s.dismissed_at)
      || jsonb_build_object('relab_state', s.relab_state, 'relab_finds', s.relab_finds, 'relab_looked_at', s.relab_looked_at, 'relab_pick', s.relab_pick,
           'relab_ticked_at', s.relab_ticked_at, 'lives', public.report_lives_in(s, (select public.report_suburb_lib())))   -- 071: the texts follow (this line no longer closes the list)
      || jsonb_build_object('texts', (select case when t.id is not null or c.id is not null then jsonb_build_object('suburb', t.suburb, 'suburbs', to_jsonb(t.suburbs), 'status', t.status, 'mobile', t.mobile,   -- 071
           'asked_at', t.asked_at, 'checked_at', t.checked_at, 'stopped_at', t.stopped_at, 'stop_how', t.stop_how, 'consent_at', t.consent_at, 'consent_words', t.consent_words,   -- 071
           'number_stopped', public.text_stopped(t.mobile_e164),   -- 071 (review): the number asked to stop
           'texts_on', coalesce((select x.texts_on from public.offer_settings x limit 1), false),   -- 071 (third review): the off switch, so "on" says texting is off
           'held', public.report_texts_held(),   -- 071 (fourth review): texts held (replies starved, or not read cleanly lately), so "on" says texting is paused
           'call', case when c.id is not null then jsonb_build_object('mobile', c.mobile, 'status', c.status, 'asked_at', c.asked_at, 'checked_at', c.checked_at, 'stopped_at', c.stopped_at,   -- 071
             'stop_how', c.stop_how, 'number_stopped', public.text_stopped(c.mobile_e164), 'call_words', c.call_words, 'call_words_at', c.call_words_at) end,   -- 071 (second review)
           'sent', (select coalesce(jsonb_agg(jsonb_build_object('at', g.created_at, 'status', g.status, 'purpose', g.purpose, 'body', g.body, 'error', g.error) order by g.created_at desc), '[]'::jsonb)   -- 071
                      from (select * from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id in (t.id, c.id) order by g.created_at desc limit 5) g)) end   -- 071
           from (select 1) one left join public.report_texts t on t.signup_id = s.id and t.kind = 'sold' left join public.report_texts c on c.signup_id = s.id and c.kind = 'call'))   -- 071
      order by s.created_at), '[]'::jsonb)   -- 071
    from public.report_signups s where s.lead_id = p_lead);
end $$;

revoke all on function public.report_text_subs_all(text[]), public.report_text_hit(text[], jsonb), public.report_text_names(text[]),
  public.report_text_confirm(text[], text), public.report_text_sales(text[], jsonb, text) from public, anon, authenticated, service_role;

  -- ── what it changes, and what it leaves ──
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all(six || fresh);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_after
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(six);
  out := out || 'no other function changed: ' || (others_before = others_after) || '; the same six, with their owner, grants and security: ' || (meta_before = meta_after) || '; ';
  out := out || 'the words with a price are gone from the database: ' || (not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname = 'report_text_sold' or p.prosrc like '%report_text_sold(%'))) || '; ';
  out := out || 'the five new functions are nobody''s to call: ' || (select count(*) = 5 and not bool_or(has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')
    or has_function_privilege('service_role', p.oid, 'execute')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(fresh)) || '; ';
  select md5(coalesce(string_agg((to_jsonb(t) - 'suburbs' - 'updated_at')::text, '|' order by t.id), '')) into tab_after from public.report_texts t;
  select md5(coalesce(string_agg((to_jsonb(t) - 'lands' - 'sale_ids')::text, '|' order by t.id), '')) into log_after from public.text_log t;
  out := out || 'the requests and the texts there now are untouched but for the new list, filled from their one suburb: ' || (tab_before = tab_after and log_before = log_after
    and not exists (select 1 from public.report_texts where suburbs is distinct from case when suburb is not null then array[suburb] end) and not exists (select 1 from public.text_log where lands is not null)) || E';\n';

  -- ── the words ──
  out := out || 'the first text confirms, one suburb: ' || (public.report_text_confirm(array['Rbvale'], link) = 'You''re signed up for home sale texts in Rbvale. Tap to confirm: ' || link || tail)
    || '; two: ' || (public.report_text_names(array['Rbvale', 'Rbhill']) = 'Rbvale and Rbhill') || '; three: ' || (public.report_text_names(array['Rbvale', 'Rbhill', 'Rbdale']) = 'Rbvale, Rbhill and Rbdale')
    || '; five: ' || (public.report_text_names(array['Rbvale', 'Rbhill', 'Rbdale', 'Rba', 'Rbb']) = 'Rbvale, Rbhill and 3 more') || '; ';
  j := jsonb_build_array(jsonb_build_array(gen_random_uuid(), '4 Rbsample Lane', 'Rbvale', today, 520000, 3, 1, 1, 9, 0));
  out := out || 'one sale: the address and an invitation: ' || (public.report_text_sales(array['Rbhill', 'Rbvale'], j, link) = 'Just sold in Rbvale: 4 Rbsample Lane. See the price in your sales report: ' || link || tail) || '; ';
  j := j || jsonb_build_array(jsonb_build_array(gen_random_uuid(), '8 Rbsample Road', 'Rbvale', today, 645000, 3, 1, 1, 9, 0));
  out := out || 'two in one suburb: ' || (public.report_text_sales(array['Rbhill', 'Rbvale'], j, link) = '2 homes just sold in Rbvale: 4 Rbsample Lane; 8 Rbsample Road. See the prices in your sales report: ' || link || tail) || '; ';
  j := j || jsonb_build_array(jsonb_build_array(gen_random_uuid(), '1 Rbhill Road', 'Rbhill', today, 700000, 3, 1, 1, 9, 0));
  out := out || 'three across two suburbs, in the order chosen: ' || (public.report_text_sales(array['Rbhill', 'Rbvale'], j, link) = '3 homes just sold in Rbhill and Rbvale: 4 Rbsample Lane, Rbvale; 8 Rbsample Road, Rbvale and 1 more. See the prices in your sales report: ' || link || tail) || '; ';
  ok := true;
  for r in select n, l, m from generate_series(1, 6) n, unnest(array[5, 30, 60]) l, unnest(array[10, 60, 200]) m loop
    select jsonb_agg(jsonb_build_array(gen_random_uuid(), repeat('9', r.m), left(repeat(chr(64 + x), r.l), r.l), today, 987654, 3, 1, 1, 9, 0)) into j from generate_series(1, r.n) x;
    body := public.report_text_sales((select array_agg(left(repeat(chr(64 + x), r.l), r.l)) from generate_series(1, r.n) x), j, link);
    ok := ok and length(body) <= 306 and body like '%' || link || tail and body not like '%$%' and body not like '%987%654%';
    ok := ok and length(public.report_text_confirm((select array_agg(left(repeat(chr(64 + x), r.l), r.l)) from generate_series(1, r.n) x), link)) <= 306;
  end loop;
  out := out || 'every length within two parts (306), with the link, the sender and the way to stop, and never a price: ' || ok || E';\n';

  -- ── asking for several suburbs ──
  update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id;
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values
    ('Rbvale', today - 3, 612000, 'other', '21 Rbexample Street', 24, now() - interval '3 hours'), ('Rbhill', today - 5, 700000, 'other', '1 Rbhill Road', 10, now() - interval '3 hours'),
    ('Rbdale', today - 50, 710000, 'other', '2 Rbdale Road', 30, now() - interval '3 hours');
  delete from public.report_cache where id = 1;
  good := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint);
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbmulti', 'email', 'rb-ts-a@example.com', 'stamp', good), 'rb-ts-net-a'); tka := j->>'token'; sa := (j->>'id')::uuid;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbsingle', 'email', 'rb-ts-b@example.com', 'stamp', good), 'rb-ts-net-b'); tkb := j->>'token'; sb := (j->>'id')::uuid;
  j := public.report_public_report(tka, 'rb-ts-net-a'); perform public.report_public_report(tkb, 'rb-ts-net-b');
  select lead_id into la from public.report_signups where id = sa;
  out := out || 'the card''s words: ' || (j->'texts'->>'on' = 'true' and j->'texts'->'ask'->>'line' = 'A short text when a home sells in the suburbs you choose, with a link to see it in your report.'
    and j->'texts'->'ask'->>'words' = 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in the suburbs you choose. Reply STOP to end, free.' and j->'texts'->'suburbs' = 'null'::jsonb) || '; ';
  ok := true;
  foreach v in array array['{"suburbs": []}', '{"suburbs": ["Rbvale", "Rbnowhere"]}', '{"suburbs": ["Rbvale", null]}', '{"suburbs": [["Rbvale"]]}', '{"suburbs": "Rbvale"}', '{"suburbs": ["Rbvale", ""]}', '{}'] loop
    begin perform public.report_public_texts(tka, 'rb-ts-net-a', v::jsonb || '{"mobile": "029 9999 9601"}'); ok := false;
    exception when others then ok := ok and sqlerrm = 'Please choose a suburb from the list'; end;
  end loop;
  begin perform public.report_public_texts(tka, 'rb-ts-net-a', jsonb_build_object('mobile', '029 9999 9601', 'suburbs', (select jsonb_agg('Rbvale'::text) from generate_series(1, 201)))); ok := false;
  exception when others then ok := ok and sqlerrm = 'Please choose a suburb from the list'; end;
  out := out || 'an empty list, one not in the report, nulls and a flood refused, nothing kept: ' || (ok and not exists (select 1 from public.report_texts where signup_id = sa)) || '; ';
  j := public.report_public_texts(tka, 'rb-ts-net-a', '{"suburb": "Rbvale", "suburbs": ["Rbvale", " Rbhill ", "Rbvale"], "mobile": "029 9999 9601"}');
  body := j->'send'->>'body'; code := substring(body from '\?s=([A-Za-z0-9_-]{12}) ');
  select * into q from public.report_texts where signup_id = sa and kind = 'sold';
  out := out || 'two suburbs asked for (one twice): kept once each, in order, the first beside them, with the consent words: ' || (q.suburbs = array['Rbvale', 'Rbhill'] and q.suburb = 'Rbvale' and q.status = 'waiting'
    and q.consent_words like '%about home sales in the suburbs you choose.%' and j->'texts'->'suburbs' = '["Rbvale", "Rbhill"]'::jsonb and j->'texts'->>'suburb' = 'Rbvale') || '; ';
  out := out || 'the first text only confirms, no sale and no price: ' || (body = 'You''re signed up for home sale texts in Rbvale and Rbhill. Tap to confirm: https://packages.dunnerstunner.co.nz/sales-report/?s=' || code || tail and body !~ 'sold|\$|Rbexample') || '; ';
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-ts-1', null);
  j := public.report_public_text_open(code, 'rb-ts-net-a');
  out := out || 'its link proves the number and says which suburb to open on: ' || (j->>'ok' = 'true' and j->>'suburb' = 'Rbvale' and j->>'token' is not null and (select status = 'checked' from public.report_texts where id = q.id)) || '; ';
  j := public.report_public_texts(tkb, 'rb-ts-net-b', '{"suburb": "Rbdale", "mobile": "029 9999 9602"}');
  code2 := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-ts-2', null); perform public.report_public_text_open(code2, 'rb-ts-net-b');
  out := out || 'an older page, sending one suburb, still works: ' || (select suburb = 'Rbdale' and suburbs = array['Rbdale'] and status = 'checked' from public.report_texts where signup_id = sb) || '; ';
  j := public.report_public_texts(tka, 'rb-ts-net-a', '{"suburbs": ["Rbhill", "Rbvale", "Rbdale"]}');
  out := out || 'changed to three: kept, still on, no new text: ' || (j->>'ok' = 'true' and j->'send' = 'null'::jsonb and j->'texts'->>'state' = 'on' and j->'texts'->'suburbs' = '["Rbhill", "Rbvale", "Rbdale"]'::jsonb
    and (select suburb = 'Rbhill' and suburbs = array['Rbhill', 'Rbvale', 'Rbdale'] from public.report_texts where id = q.id)) || '; ';
  ok := false; begin update public.report_texts set suburbs = array['Rbvale'] where id = q.id; exception when check_violation then ok := true; end;
  out := out || 'the table keeps the one suburb and the list in step: ' || ok || '; ';

  j := public.report_public_texts(tkc, 'rb-ts-net-o1', '{"suburbs": ["Rbvale", "Rbhill"]}'); select * into b from public.report_texts where signup_id = sc;
  ok := b.consent_words like '%in the suburbs you choose.%' and b.consent_at = now() and b.suburbs = array['Rbvale', 'Rbhill'] and j->'send' = 'null'::jsonb;
  update public.report_texts set consent_words = 'Rb words', consent_at = now() - interval '1 day' where signup_id = sc;
  j := public.report_public_texts(tkc, 'rb-ts-net-o1', '{"suburbs": ["Rbhill"]}'); select * into b from public.report_texts where signup_id = sc;
  out := out || 'a suburb added to an older request keeps the new words and time with it; one taken off leaves them: ' || (ok and b.consent_words = 'Rb words' and b.consent_at = now() - interval '1 day' and b.suburbs = array['Rbhill']) || E';\n';
  update public.report_texts set status = 'stopped', stopped_at = now(), stop_how = 'page' where signup_id = sc;

  -- ── the daily text ──
  update public.report_texts set seen_to = now() - interval '2 hours', last_text_at = now() - interval '1 day' where signup_id in (sa, sb);
  j := public.report_texts_run();
  out := out || 'no new sale: nothing to them: ' || (not exists (select 1 from jsonb_array_elements(j->'texts') e where e->>'to' in ('+642999999601', '+642999999602'))) || '; ';
  update public.report_texts set seen_to = now() - interval '2 hours', last_text_at = now() - interval '1 day' where signup_id in (sa, sb);
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values
    ('Rbvale', today - 2, 655000, 'other', '9 Rbsample Road', 9, now() - interval '1 hour'), ('Rbhill', today - 1, 640000, 'other', '4 Rbsample Lane', 9, now() - interval '1 hour');
  delete from public.report_cache where id = 1;
  j := public.report_texts_run();
  select e->>'body', (e->>'log_id')::uuid into body, code from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999601';
  out := out || 'a sale in two of three suburbs: one text for both, the newest first, no price: ' || ((select count(*) from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999601') = 1
    and body like '2 homes just sold in Rbhill and Rbvale: 4 Rbsample Lane, Rbhill; 9 Rbsample Road, Rbvale. See the prices in your sales report: https://%' || tail and body not like '%$%' and body !~ '640|655') || '; ';
  out := out || 'its link opens on the newest sale''s suburb: ' || (select lands = 'Rbhill' and purpose = 'report_sold' from public.text_log where id = code::uuid)
    || ', and says so: ' || (public.report_public_text_open(substring(body from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-ts-net-a')->>'suburb' = 'Rbhill') || '; ';
  out := out || 'nothing to the one whose suburb had no sale: ' || (not exists (select 1 from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999602')) || '; ';
  perform public.text_log_result(code::uuid, 'rb-ts-3', null);
  j := public.report_texts_run();
  out := out || 'at most one a day: ' || (not exists (select 1 from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999601')) || '; ';
  -- the same number on two sign-ups (second review): one text a day to it, never a sale it has had, and never one lost
  update public.market_sales set created_at = now() - interval '5 days' where suburb in ('Rbvale', 'Rbhill', 'Rbdale') and address in ('21 Rbexample Street', '1 Rbhill Road', '2 Rbdale Road');
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values ('Rbvale', today - 1, 599000, 'other', '7 Rbvale Road', 9, now() - interval '30 minutes');
  delete from public.report_cache where id = 1;
  update public.report_texts set mobile = '029 9999 9601', mobile_e164 = '+642999999601', suburb = 'Rbvale', suburbs = array['Rbvale', 'Rbdale'], seen_to = now() - interval '2 hours', pending_to = null, last_text_at = null where signup_id = sb;
  j := public.report_texts_run(); select * into b from public.report_texts where signup_id = sb;
  out := out || 'a second sign-up with that number: no second text that day, and its mark waits: ' || (j->'texts' = '[]'::jsonb and b.seen_to = now() - interval '2 hours') || '; ';
  update public.text_log set created_at = created_at - interval '1 day' where to_norm = '+642999999601' and purpose = 'report_sold';
  update public.report_texts set last_text_at = now() where signup_id = sa;   -- (the first one's own turn comes after)
  j := public.report_texts_run();
  out := out || 'the next day it gets only the sale it has not had: ' || coalesce((select count(*) = 1 and min(e->>'body') like 'Just sold in Rbvale: 7 Rbvale Road. See the price in your sales report: %' from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999601'), false) || '; ';
  perform public.text_log_result((j->'texts'->0->>'log_id')::uuid, 'rb-ts-4', null);
  -- the day after: the first sign-up's turn, with that same sale still new to its own mark
  update public.text_log set created_at = created_at - interval '1 day' where to_norm = '+642999999601' and purpose = 'report_sold';
  update public.report_texts set last_text_at = null, seen_to = now() - interval '2 hours' where signup_id = sa;
  update public.report_texts set last_text_at = now() where signup_id = sb;
  j := public.report_texts_run(); select * into b from public.report_texts where signup_id = sa;
  out := out || 'and the first sign-up is not texted it again: ' || (j->'texts' = '[]'::jsonb and b.seen_to > now() - interval '1 hour') || '; ';
  -- a text that failed counts for nothing: the sale still goes
  update public.text_log set status = 'failed', error = 'Rb failure', sent_at = null where to_norm = '+642999999601' and provider_id = 'rb-ts-4';
  update public.report_texts set seen_to = now() - interval '45 minutes' where signup_id = sa;
  j := public.report_texts_run();
  out := out || 'a sale whose text failed still goes: ' || coalesce((select count(*) = 1 and min(e->>'body') like '%7 Rbvale Road%' from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999601'), false) || '; ';
  update public.text_log set created_at = created_at - interval '1 day' where to_norm = '+642999999601' and purpose = 'report_sold';

  -- (review) a long area name chosen second, with the newest sale: the run still goes
  insert into public.suburb_groups (name, suburbs, mode) values ('Rbarea ' || repeat('x', 66), array['Rblong One', 'Rblong Two'], 'one_suburb');
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values ('Rblong One', today, 599000, 'other', '1 Rblong Road', 9, now() - interval '1 hour');
  delete from public.report_cache where id = 1;
  j := public.report_public_texts(tka, 'rb-ts-net-a', jsonb_build_object('suburbs', jsonb_build_array('Rbvale', 'Rbarea ' || repeat('x', 66))));
  update public.report_texts set seen_to = now() - interval '2 hours', last_text_at = null, pending_to = null where signup_id = sa;
  update public.text_log set created_at = created_at - interval '1 day' where to_norm = '+642999999601' and purpose = 'report_sold';
  ok := false; begin j := public.report_texts_run(); ok := (select count(*) = 1 from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999601' and e->>'body' like '%1 Rblong Road%'); exception when check_violation then ok := false; end;
  out := out || 'an area with a long name goes too: ' || ok || '; ';

  -- (review) many sales and many suburbs: quick (the live project has its own thousands; a copy with few gets invented ones)
  if (select count(*) from public.market_sales) < 2000 then
    insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at)
      select 'Rbtown ' || (n % 60), today - (n % 300), 500000 + n, 'other', n || ' Rbmany Street', 9, now() - interval '3 hours' from generate_series(1, 2500) n;
  end if;
  delete from public.report_cache where id = 1; perform public.report_cache_fresh();
  select array_agg(x) into ents from (select unnest(public.report_text_entries((select c.rows from public.report_cache c where c.id = 1))) x limit 60) q;
  update public.report_texts set suburb = ents[1], suburbs = ents, seen_to = now() - interval '4 hours', last_text_at = null, pending_to = null where signup_id = sa;
  update public.text_log set created_at = created_at - interval '1 day' where to_norm = '+642999999601' and purpose = 'report_sold';
  insert into public.report_signups (token_hash, first_name, last_name, email, net_hash, via, opened_at, last_opened_at)
    select encode(extensions.digest('rb-ts-many-' || n, 'sha256'), 'hex'), 'Rbtest', 'Rbmany', 'rb-ts-many' || n || '@example.com', repeat('b', 64), 'online', now(), now() from generate_series(10, 49) n;
  insert into public.report_texts (signup_id, kind, suburb, suburbs, mobile, mobile_e164, status, checked_at, proven_at, consent_words, consent_at, seen_to)
    select g.id, 'sold', ents[1], ents, '029 9999 95' || substring(g.email from 'many(..)'), '+6429999995' || substring(g.email from 'many(..)'), 'checked', now(), now(), 'Rb words', now(), now() - interval '4 hours'
      from public.report_signups g where g.email like 'rb-ts-many%@example.com';
  -- a sale new to all of them
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) select x, today, 555000, 'other', '3 Rbnew Street', 9, now() - interval '1 hour' from unnest(public.report_text_subs(ents[2])) x limit 1;
  update public.text_log set created_at = created_at - interval '2 days' where created_at > now() - interval '1 day';   -- room under the day's 50
  delete from public.report_cache where id = 1; perform public.report_cache_fresh();
  t0 := clock_timestamp(); j := public.report_texts_run();
  out := out || 'the run for 40 people with ' || cardinality(ents) || ' suburbs each and thousands of sales, under 3 seconds: '
    || (cardinality(ents) >= 50 and (select count(*) from jsonb_array_elements(j->'texts') e where e->>'to' like '+6429999995%') = 40 and clock_timestamp() - t0 < interval '3 seconds') || ' (' || round(extract(epoch from clock_timestamp() - t0)::numeric, 1) || 's); ';
  update public.report_texts set suburb = 'Rbhill', suburbs = array['Rbhill', 'Rbvale'] where signup_id = sa;

  -- ── Tim's lead page ──
  perform set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text, true);
  j := public.agent_report_signups(la);
  perform set_config('request.jwt.claims', '', true);
  out := out || 'the lead page gets every suburb: ' || coalesce((select e->'texts'->'suburbs' = '["Rbhill", "Rbvale"]'::jsonb and e->'texts'->>'suburb' = 'Rbhill' from jsonb_array_elements(j) e where e->>'id' = sa::text), false) || '; ';
  j := public.report_public_texts(tka, 'rb-ts-net-a', '{"stop": "true"}');
  out := out || 'stop still stops it: ' || (j->'texts'->>'state' = 'stopped' and (select status = 'stopped' and stop_how = 'page' from public.report_texts where signup_id = sa)) || ';';

  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' or out is null then 'PROBLEMS: ' || coalesce((select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g'))::text, 'a check gave no answer') else 'all checks passed' end || E'\n' || coalesce(out, '');
  raise exception 'ROLLBACK %', out;
end $t$;
