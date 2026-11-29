-- Rollback test for migration 039 (everything that sold in the past year, and suburbs joined as one suburb). Run with
-- onboarding/tests/appraisal-suburb-year-rollback.js, which puts the whole migration inside the block, so one statement applies it, runs
-- the checks and then raises, which undoes it all. Nothing is kept. The output is the exception message: lower case reads as expected; a
-- line in CAPITALS means something was wrong. Needs 033 to 038 and their stand-ins (tests/appraisal-send-standin.sql says how the
-- stand-in is built; then 037). Self-contained: it makes every row it needs (invented data only, every name and address marked RB).
-- The agent is the first row of public.agents, as in 032's to 038's tests.
do $t$
declare out text := ''; x text; x2 text; n int; j jsonb; ss jsonb; r record; pid uuid; aid uuid; aid2 uuid; aid3 uuid; gid uuid; sid uuid;
  def_before text; def_after text; send_before text; acl_before text; groups_before text; views_before text; sales_before text; others_before text;
  td date := (now() at time zone 'Pacific/Auckland')::date; fd date;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  body text := E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim';
  -- the function's text with its "everything that sold" block and the new declarations taken out: what must be unchanged
  rest text;
begin
  fd := (td - interval '12 months')::date;
  insert into public.suburb_groups (name, suburbs) values ('RB existing never mix', array['Rbnever', 'Rbvale']) returning id into gid;
  select pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure) into def_before;
  select md5(pg_get_functiondef('public.agent_appraisal_send(uuid,text[],text,text,jsonb)'::regprocedure)) into send_before;
  select coalesce(proacl::text, '') || '|' || prosecdef::text || '|' || coalesce(array_to_string(proconfig, ','), '') || '|' || provolatile::text into acl_before from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname <> 'appraisal_snapshot_build' and p.prokind = 'f';
  select string_agg(to_jsonb(g)::text, '|' order by id) into groups_before from public.suburb_groups g;
  select string_agg(to_jsonb(v)::text, '|' order by id) into views_before from public.appraisal_views v;
  select string_agg(to_jsonb(s)::text, '|' order by id) into sales_before from public.market_sales s;

  alter table public.suburb_groups drop constraint suburb_groups_mode_check;
alter table public.suburb_groups add constraint suburb_groups_mode_check check (mode in ('never_mix', 'case_by_case', 'one_suburb'));

create function public.ap_suburb_name(t text) returns text language sql immutable set search_path = public as $$
  select btrim(regexp_replace(coalesce(t, ''), '[ \t\n\r\f\v ]+', ' ', 'g'), ' ')
$$;
revoke all on function public.ap_suburb_name(text) from public, anon, authenticated;

create function public.appraisal_suburb_sales(p_suburb text) returns jsonb
language plpgsql stable set search_path = public as $$
declare sub text := public.ap_suburb_name(p_suburb); td date := (now() at time zone 'Pacific/Auckland')::date; fd date; subs text[]; others text[]; ssales jsonb;
begin
  if sub = '' then return null; end if;
  fd := (td - interval '12 months')::date;
  select coalesce(array_agg(q.nm order by lower(q.nm) collate "C"), '{}') into others from (
    select distinct on (lower(public.ap_suburb_name(u.sb))) public.ap_suburb_name(u.sb) nm
      from public.suburb_groups g, unnest(g.suburbs) with ordinality as u(sb, ord)
     where g.mode = 'one_suburb' and exists (select 1 from unnest(g.suburbs) as w(sb) where lower(public.ap_suburb_name(w.sb)) = lower(sub))
       and public.ap_suburb_name(u.sb) <> '' and lower(public.ap_suburb_name(u.sb)) <> lower(sub)
     order by lower(public.ap_suburb_name(u.sb)), g.name collate "C", g.id, u.ord) q;
  subs := array[sub] || others;
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('suburb', ms.suburb, 'sold_on', ms.sold_on, 'price', ms.price, 'address', ms.address, 'bedrooms', ms.bedrooms,
      'bathrooms', ms.bathrooms, 'floor_m2', ms.floor_m2, 'land_m2', ms.land_m2, 'days_to_sell', ms.days_to_sell, 'source', ms.source))
      order by ms.sold_on desc, ms.address collate "C", ms.price, ms.id), '[]'::jsonb)
    into ssales from public.market_sales ms
   where ms.sold_on >= fd and ms.sold_on <= td and lower(public.ap_suburb_name(ms.suburb)) = any (select lower(z.sb) from unnest(subs) as z(sb));
  return jsonb_build_object('suburb', sub, 'suburbs', to_jsonb(subs),
    'area', case when cardinality(subs) < 2 then sub else array_to_string(subs[1:cardinality(subs) - 1], ', ') || ' and ' || subs[cardinality(subs)] end,
    'from', to_char(fd, 'YYYY-MM-DD'), 'to', to_char(td, 'YYYY-MM-DD'), 'rows', ssales);
end $$;
revoke all on function public.appraisal_suburb_sales(text) from public, anon, authenticated;

create function public.agent_appraisal_suburb_sales(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare s text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select coalesce(v.setup->>'suburb', '') into s from public.appraisal_views v where v.id = p_id;
  if not found then raise exception 'Appraisal not found'; end if;
  return public.appraisal_suburb_sales(s);
end $$;
revoke all on function public.agent_appraisal_suburb_sales(uuid) from public, anon;
grant execute on function public.agent_appraisal_suburb_sales(uuid) to authenticated;


create or replace function public.appraisal_snapshot_build(p_id uuid, p_extras jsonb default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r public.appraisal_views; secs jsonb; flds jsonb; comps jsonb := '[]'::jsonb; photos jsonb := '{}'::jsonb; months jsonb := '[]'::jsonb;
  assets jsonb := '{}'::jsonb; home jsonb := '{}'::jsonb; reviews jsonb := '[]'::jsonb; paths jsonb := '[]'::jsonb; left_out jsonb := '[]'::jsonb;
  c record; m record; a record; d record; rv record; x text; prob text; ad text; cmp text; nmax int; ids uuid[]; marea text;
  extras jsonb; sub text; lm date; ssales jsonb; sp jsonb; site jsonb; k text; v jsonb; img text; about jsonb := '{}'::jsonb;
begin
  select * into r from public.appraisal_views where id = p_id;
  if not found then raise exception 'Appraisal not found'; end if;
  -- the sections: each rebuilt from the keys its type draws (appraisal_section_clean); unknown types and keys never reach a vendor
  select coalesce(jsonb_agg(public.appraisal_section_clean(s) order by i) filter (where public.appraisal_section_clean(s) is not null), '[]'::jsonb) into secs
    from jsonb_array_elements(r.sections) with ordinality as e(s, i);
  -- the figures: each range, the bedrooms wording and the method, nothing else
  flds := jsonb_strip_nulls(jsonb_build_object(
    'ranges', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('key', public.ap_s(q->'key'), 'option', public.ap_s(q->'option'), 'involves', public.ap_s(q->'involves'), 'low', public.ap_n(q->'low'), 'high', public.ap_n(q->'high'))) order by i), '[]'::jsonb)
                 from jsonb_array_elements(case when jsonb_typeof(r.fields->'ranges') = 'array' then r.fields->'ranges' else '[]'::jsonb end) with ordinality as e(q, i) where jsonb_typeof(q) = 'object'),
    'bedrooms', public.ap_s(r.fields->'bedrooms'),
    'method', case when jsonb_typeof(r.fields->'method') = 'object' then jsonb_strip_nulls(jsonb_build_object('name', public.ap_s(r.fields->'method'->'name'), 'key', public.ap_s(r.fields->'method'->'key'), 'text', public.ap_s(r.fields->'method'->'text'))) end));
  prob := public.appraisal_wording_problem(jsonb_build_array(secs, flds, r.title, r.prepared_for, r.address));
  if prob <> '' then raise exception '%', prob; end if;
  -- no link, phone number or email in the wording (the library header's own link is the photo itself, and the file and photo ids are
  -- references, not wording: an id such as "...-0123-4567-..." would read as a phone number)
  x := public.appraisal_contact_find(jsonb_build_array((select coalesce(jsonb_agg(s - 'url' - 'asset' - 'photos'), '[]'::jsonb) from jsonb_array_elements(secs) s), flds - 'ranges',
    (select coalesce(jsonb_agg(q - 'key' - 'low' - 'high'), '[]'::jsonb) from jsonb_array_elements(coalesce(flds->'ranges', '[]'::jsonb)) q), r.title, r.prepared_for));
  if x is not null then
    raise exception 'This wording holds a link, a phone number or an email, which don''t belong on an appraisal: "%". Change it on the set-up or sections screen, then send.', left(x, 80);
  end if;

  -- the shown comparables, the vendor's fields only (never Tim's private note, the source, its link or reference)
  for c in select * from public.appraisal_comps where appraisal_id = r.id and shown order by position, created_at, id loop
    prob := public.appraisal_wording_problem(jsonb_build_array(c.address, c.suburb, c.method, c.agency));
    if prob <> '' then raise exception 'The comparable at %: %', c.address, prob; end if;
    x := public.appraisal_contact_find(jsonb_build_array(c.address, c.suburb, c.method, c.agency));
    if x is not null then raise exception 'The comparable at % holds a link, a phone number or an email: "%". Change it on the Comparables screen, then send.', c.address, left(x, 80); end if;
    -- how it compares: Tim's ticked wording only, and it must pass both checks
    cmp := null;
    if c.compare_ticked and btrim(c.compare_text) <> '' then
      prob := public.appraisal_wording_problem(to_jsonb(c.compare_text));
      if prob <> '' then raise exception 'How % compares: %', c.address, prob; end if;
      if public.appraisal_contact_problem(c.compare_text) then
        raise exception 'How % compares holds a link, a phone number or an email. Change it on the Comparables screen, then send.', c.address;
      end if;
      cmp := c.compare_text;
    end if;
    -- another agency's advertisement is a quote: shown only when it passes both checks, otherwise left out and listed for Tim
    ad := null;
    if btrim(c.ad_text) <> '' then
      if public.appraisal_wording_problem(to_jsonb(c.ad_text)) <> '' then
        left_out := left_out || jsonb_build_object('what', 'advertisement', 'comp', c.address, 'why', public.appraisal_wording_problem(to_jsonb(c.ad_text)));
      elsif public.appraisal_contact_problem(c.ad_text) then
        left_out := left_out || jsonb_build_object('what', 'advertisement', 'comp', c.address, 'why', 'It holds a link, a phone number or an email.');
      else ad := c.ad_text; end if;
    end if;
    comps := comps || jsonb_strip_nulls(jsonb_build_object('id', c.id, 'position', c.position, 'status', c.status, 'address', c.address,
      'suburb', nullif(c.suburb, ''), 'price', c.price, 'sold_on', c.sold_on, 'listed_on', c.listed_on, 'method', nullif(c.method, ''), 'days_to_sell', c.days_to_sell,
      'bedrooms', c.bedrooms, 'bathrooms', c.bathrooms, 'floor_m2', c.floor_m2, 'land_m2', c.land_m2, 'cv', c.cv, 'agency', nullif(c.agency, ''),
      'sold_by_tim', c.sold_by_tim, 'ad_text', ad, 'compare_text', cmp, 'compare_ticked', cmp is not null, 'ring', c.ring, 'distance_m', c.distance_m, 'shown', true));
    -- its photos, the print photo first
    for m in select * from public.appraisal_media where appraisal_id = r.id and comp_id = c.id order by cover desc, position, created_at, id loop
      photos := jsonb_set(photos, array[c.id::text], coalesce(photos->(c.id::text), '[]'::jsonb) || jsonb_build_object('path', m.path, 'cover', m.cover));
      paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', m.path);
    end loop;
  end loop;

  -- the market report, when Tim switched it on: only the area the report draws and only the months it draws (market-core.js pickArea
  -- and lastYear: Tim's area, else Dunedin, else Dunedin City, else the area with the most months; its latest twelve calendar months).
  -- Public monthly figures only, never market_sales.
  if coalesce(r.setup->>'market', '') = 'true' then
    select q.area into marea from (select mm.area, count(*) n from public.market_months mm group by mm.area) q
     order by (lower(btrim(q.area)) = lower(btrim(coalesce(r.setup->>'marketArea', ''))) and btrim(coalesce(r.setup->>'marketArea', '')) <> '') desc,
              (lower(btrim(q.area)) = 'dunedin') desc, (lower(btrim(q.area)) = 'dunedin city') desc, q.n desc, q.area collate "C" asc limit 1;
    if marea is not null then
      select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('area', mm.area, 'month', mm.month, 'median', mm.median, 'lower_quartile', mm.lower_quartile,
          'upper_quartile', mm.upper_quartile, 'sales', mm.sales, 'days_to_sell', mm.days_to_sell, 'bands', mm.bands, 'source', mm.source, 'gathered_at', mm.gathered_at)) order by mm.month), '[]'::jsonb)
        into months from public.market_months mm
       where mm.area = marea and mm.month >= ((select max(x.month) from public.market_months x where x.area = marea) - interval '11 months')::date;
    end if;
  end if;

  -- the header and the video introduction: the files the sections name, frozen by path
  select coalesce(array_agg((s->>'asset')::uuid), '{}') into ids from jsonb_array_elements(secs) s
   where ((s->>'type' = 'header' and s->>'src' = 'asset') or s->>'type' = 'intro') and (s->>'asset') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  for a in select * from public.appraisal_assets where appraisal_id = r.id and id = any(ids) loop
    assets := assets || jsonb_build_object(a.id::text, jsonb_strip_nulls(jsonb_build_object('bucket', a.bucket, 'path', a.path, 'still_path', a.still_path, 'mime', a.mime_type, 'kind', a.kind, 'role', a.role)));
    paths := paths || jsonb_build_object('bucket', a.bucket, 'path', a.path);
    if a.still_path is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', a.still_path); end if;
  end loop;

  -- the mockup's photos: photos on this property's file, not removed, as chosen in the sections
  select coalesce(array_agg((p #>> '{}')::uuid), '{}') into ids from (select jsonb_array_elements(case when jsonb_typeof(s->'photos') = 'array' then s->'photos' else '[]'::jsonb end) p
      from jsonb_array_elements(secs) s where s->>'type' = 'home') q
   where jsonb_typeof(p) = 'string' and (p #>> '{}') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  for d in select * from public.property_documents where property_id = r.property_id and id = any(ids) and kind = 'Photo' and archived_at is null
             and bucket = 'property-files' and coalesce(mime_type, '') like 'image/%' loop
    home := home || jsonb_build_object(d.id::text, jsonb_strip_nulls(jsonb_build_object('path', d.path, 'room', nullif(d.room, ''))));
    paths := paths || jsonb_build_object('bucket', 'property-files', 'path', d.path);
  end loop;

  -- Tim's ticked Google reviews, newest first, as they are now: a review that fails either check is left out and listed
  if exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'reviews') then
    select greatest(1, least(12, coalesce((select (s->>'max')::int from jsonb_array_elements(secs) s where s->>'type' = 'reviews' and (s->>'max') ~ '^[0-9]{1,2}$' limit 1), 6))) into nmax;
    for rv in select * from public.tim_reviews where ticked and removed_at is null and rating between 1 and 5 order by reviewed_on desc, id loop
      exit when jsonb_array_length(reviews) >= nmax;
      if public.appraisal_wording_problem(jsonb_build_array(rv.body, rv.reviewer)) <> '' or public.appraisal_contact_problem(rv.body) then
        left_out := left_out || jsonb_build_object('what', 'review', 'reviewer', rv.reviewer, 'why', 'It mentions a fee or "as is", or holds a link, a phone number or an email.');
        continue;
      end if;
      reviews := reviews || jsonb_strip_nulls(jsonb_build_object('id', rv.id, 'reviewer', rv.reviewer, 'rating', rv.rating, 'reviewed_on', rv.reviewed_on, 'body', nullif(rv.body, ''),
        'url', case when rv.url ~ '^https://[^[:space:]"''<>]+$' then rv.url end, 'ticked', true));
    end loop;
  end if;

  -- ── what the look (038) also draws, frozen as it was at sending ──
  -- the vendor's own figures for the "Yours" column, only beside shown comparables (the live page works them out only then)
  extras := jsonb_strip_nulls(jsonb_build_object('subject', case when jsonb_array_length(comps) > 0 and jsonb_typeof(p_extras) = 'object' and p_extras ? 'subject'
    then public.ap_subject(p_extras->'subject', coalesce(r.setup->>'showCv', '') = 'true') end));
  -- everything that sold in their suburb in the past year, and in suburbs Tim has joined with it as one (039: appraisal_suburb_sales,
  -- the same function Tim's live page reads through agent_appraisal_suburb_sales, so the sealed copy draws what the live page drew)
  sub := btrim(coalesce(r.setup->>'suburb', ''));
  if public.ap_suburb_name(sub) <> '' then
    extras := extras || jsonb_build_object('suburbSales', public.appraisal_suburb_sales(sub));
  end if;
  -- Tim's About and contact as the public saw it at that moment (038 site_profile_public: off stays off), its drawn fields only, and his
  -- picture and About images from the copies made at Send (a picture not copied is left out, and listed for Tim)
  sp := public.site_profile_public();
  if jsonb_typeof(sp) = 'object' then
    for k, v in select e.key, e.value from jsonb_each(case when jsonb_typeof(sp->'about') = 'object' then sp->'about' else '{}'::jsonb end) as e where e.key in ('tim', 'agency') and jsonb_typeof(e.value) = 'object' loop
      img := public.ap_site_copy(r.id, v->>'image_path');
      if img is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', img);
      elsif coalesce(v->>'image_path', '') <> '' then left_out := left_out || jsonb_build_object('what', 'picture', 'which', 'your About image', 'why', 'It couldn''t be copied into the appraisal.'); end if;
      about := about || jsonb_build_object(k, jsonb_strip_nulls(jsonb_build_object('heading', public.ap_s(v->'heading'), 'body', public.ap_s(v->'body'), 'image', img)));
    end loop;
    img := public.ap_site_copy(r.id, sp->>'photo_path');
    if img is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', img);
    elsif coalesce(sp->>'photo_path', '') <> '' then left_out := left_out || jsonb_build_object('what', 'picture', 'which', 'your profile picture', 'why', 'It couldn''t be copied into the appraisal.'); end if;
    site := jsonb_strip_nulls(jsonb_build_object('name', public.ap_s(sp->'name'), 'licence', public.ap_s(sp->'licence'), 'phone', public.ap_s(sp->'phone'), 'email', public.ap_s(sp->'email'),
      'photo', img, 'about', about,
      'channels', (select coalesce(jsonb_agg(jsonb_build_object('key', ch->>'key', 'value', coalesce(ch->>'value', '')) order by i), '[]'::jsonb)
                     from jsonb_array_elements(case when jsonb_typeof(sp->'channels') = 'array' then sp->'channels' else '[]'::jsonb end) with ordinality as e(ch, i)
                    where jsonb_typeof(ch) = 'object' and ch->>'key' in ('call', 'text', 'email', 'form', 'whatsapp', 'messenger', 'discord', 'telegram', 'signal'))));
    extras := extras || jsonb_build_object('site', site);
  end if;

  return jsonb_build_object('content', jsonb_build_object('v', 1, 'title', r.title, 'address', r.address, 'prepared_for', r.prepared_for, 'prepared_on', r.prepared_on,
      'kind', r.kind, 'sections', secs, 'fields', flds,
      'setup', jsonb_build_object('v', 1, 'market', coalesce(r.setup->>'market', '') = 'true', 'marketArea', coalesce(r.setup->>'marketArea', '')),
      'comps', comps, 'photos', photos, 'months', months, 'assets', assets, 'homePhotos', home, 'reviews', reviews) || extras,
    'paths', paths, 'left_out', left_out);
end $$;
revoke all on function public.appraisal_snapshot_build(uuid, jsonb) from public, anon, authenticated;

  -- ── nothing already there changed ──
  select string_agg(to_jsonb(g)::text, '|' order by id) into x from public.suburb_groups g;
  if x is distinct from groups_before then out := out || 'AN EXISTING GROUP CHANGED; '; else out := out || 'groups unchanged (an existing one keeps its mode); '; end if;
  select string_agg(to_jsonb(v)::text, '|' order by id) into x from public.appraisal_views v;
  if x is distinct from views_before then out := out || 'AN EXISTING APPRAISAL CHANGED; '; else out := out || 'appraisals unchanged; '; end if;
  select string_agg(to_jsonb(s)::text, '|' order by id) into x from public.market_sales s;
  if x is distinct from sales_before then out := out || 'MARKET SALES CHANGED; '; else out := out || 'market sales unchanged; '; end if;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname <> 'appraisal_snapshot_build' and p.prokind = 'f'
     and p.proname not in ('ap_suburb_name', 'appraisal_suburb_sales', 'agent_appraisal_suburb_sales');
  if x is distinct from others_before then out := out || 'ANOTHER FUNCTION CHANGED; '; else out := out || 'every other function unchanged (agent_appraisal_send included); '; end if;
  select md5(pg_get_functiondef('public.agent_appraisal_send(uuid,text[],text,text,jsonb)'::regprocedure)) into x;
  if x is distinct from send_before then out := out || 'AGENT_APPRAISAL_SEND CHANGED; '; end if;
  select coalesce(proacl::text, '') || '|' || prosecdef::text || '|' || coalesce(array_to_string(proconfig, ','), '') || '|' || provolatile::text into x from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;
  if x is distinct from acl_before then out := out || 'SNAPSHOT BUILD GRANTS OR SETTINGS CHANGED: ' || x || '; '; else out := out || 'snapshot build: same grants, security definer, search_path and volatility (' || x || '); '; end if;
  -- the function word for word as before, outside the "everything that sold" block and the one new declaration line
  select pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure) into def_after;
  x := def_before; x2 := def_after;
  x := left(x, position('  -- everything that sold in their suburb' in x) - 1) || substr(x, position('  -- Tim''s About and contact as the public saw it' in x));
  x2 := left(x2, position('  -- everything that sold in their suburb' in x2) - 1) || substr(x2, position('  -- Tim''s About and contact as the public saw it' in x2));
  if x = x2 and def_before <> def_after then out := out || 'snapshot build: only the "everything that sold" block changed (declarations included); '; else out := out || 'SNAPSHOT BUILD CHANGED OUTSIDE ITS BLOCK; '; end if;

  -- ── the new functions: who may call them, and how a name is matched ──
  select string_agg(p.proname || '=' || coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), ''), ' ' order by p.proname) into x from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proname in ('ap_suburb_name', 'appraisal_suburb_sales', 'agent_appraisal_suburb_sales');
  if x = 'agent_appraisal_suburb_sales={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}/true/search_path=public'
       || ' ap_suburb_name={postgres=X/postgres,service_role=X/postgres}/false/search_path=public'
       || ' appraisal_suburb_sales={postgres=X/postgres,service_role=X/postgres}/false/search_path=public'
  then out := out || 'new functions: Tim''s wrapper for authenticated (security definer), the other two for nobody; ';
  else out := out || 'NEW FUNCTION GRANTS WRONG: ' || coalesce(x, 'none') || '; '; end if;
  x := public.ap_suburb_name(E'\t Rb' || chr(160) || chr(160) || E'vale\n ' || chr(160));
  if x = 'Rb vale' and public.ap_suburb_name(null) = '' and public.ap_suburb_name(chr(160) || E'\t') = '' then out := out || 'names: tabs, line breaks and non-breaking spaces run together and trimmed; ';
  else out := out || 'NAME RULE WRONG: [' || coalesce(x, 'null') || ']; '; end if;

  -- ── the third mode ──
  select pg_get_constraintdef(oid) into x from pg_constraint where conrelid = 'public.suburb_groups'::regclass and conname = 'suburb_groups_mode_check';
  if x like '%never_mix%' and x like '%case_by_case%' and x like '%one_suburb%' then out := out || 'mode: never_mix, case_by_case or one_suburb; '; else out := out || 'MODE CHECK WRONG: ' || coalesce(x, 'none') || '; '; end if;
  begin insert into public.suburb_groups (name, suburbs, mode) values ('RB bad mode', array['Rbx'], 'rb_mode'); out := out || 'AN UNKNOWN MODE WAS ACCEPTED; ';
  exception when check_violation then out := out || 'an unknown mode: refused; '; end;
  select mode into x from public.suburb_groups where id = gid;
  if x = 'never_mix' then out := out || 'a new group without a mode is still never mix; '; else out := out || 'DEFAULT MODE WRONG: ' || coalesce(x, 'none') || '; '; end if;
  insert into public.suburb_groups (name, suburbs, mode) values ('RB one area', array['Rbhill', ' rbvale', E'Rbridge\t ' || chr(160)], 'one_suburb'), ('RB one area 2', array['RBHILL', 'Rbvale', 'Rbacre'], 'one_suburb'),
    ('RB other area', array['Rbother', 'Rbelse'], 'one_suburb');

  -- ── the sealed copy: the past year, the joined suburbs, newest first, the drawn fields only ──
  insert into public.properties (address) values ('RB 9 Year Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role, source) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner', 'agreement');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, setup, fields, sections) values
    (pid, 'RB year', 'RB 9 Year Street, Rbvale', 'Robin', 'draft', '{"v":1,"suburb":" Rbvale "}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, setup, fields, sections) values
    (pid, 'RB alone', 'RB 9 Year Street, Rbvale', 'Robin', 'draft', '{"v":1,"suburb":"Rbloner"}', '{}', '[]') returning id into aid2;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, setup, fields, sections) values
    (pid, 'RB none', 'RB 9 Year Street, Rbvale', 'Robin', 'draft', '{"v":1}', '{}', '[]') returning id into aid3;
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, bathrooms, property_type, source, source_ref) values
    ('Rbvale', td, 600000, 'RB-TODAY, Rbvale', 3, 1, 'RB-TYPE', 'reinz', 'RB-Y-1'),
    ('Rbhill', td - 3, 610000, 'RB-B, Rbhill', 3, 1, '', 'reinz', 'RB-Y-2'),
    (chr(160) || E'Rbhill\t', td - 3, 605000, 'RB-A, Rbhill', 3, 1, '', 'reinz', 'RB-Y-3'),
    (' rbridge ', td - 100, 620000, 'RB-RIDGE, Rbridge', 4, 2, '', 'other', 'RB-Y-4'),
    ('Rbacre', td - 200, 630000, 'RB-ACRE, Rbacre', 4, 2, '', 'reinz', 'RB-Y-5'),
    ('Rbvale', fd, 640000, 'RB-EDGE-IN, Rbvale', 3, 1, '', 'reinz', 'RB-Y-6'),
    ('Rbvale', fd - 1, 650000, 'RB-EDGE-OUT, Rbvale', 3, 1, '', 'reinz', 'RB-Y-7'),
    ('Rbhill', td + 1, 660000, 'RB-FUTURE, Rbhill', 3, 1, '', 'reinz', 'RB-Y-8'),
    ('Rbnever', td - 5, 670000, 'RB-NEVER-MIX, Rbnever', 3, 1, '', 'reinz', 'RB-Y-9'),
    ('Rbother', td - 5, 680000, 'RB-OTHER-GROUP, Rbother', 3, 1, '', 'reinz', 'RB-Y-10'),
    ('Rbloner', td - 30, 690000, 'RB-LONER, Rbloner', 3, 1, '', 'reinz', 'RB-Y-11');
  ss := public.appraisal_snapshot_build(aid, null)->'content'->'suburbSales';
  -- Tim's live page reads exactly the same value
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_suburb_sales(aid);
  execute 'reset role';
  if j = ss then out := out || 'Tim''s live read equals the sealed value; '; else out := out || 'LIVE READ DIFFERS FROM THE SEALED VALUE; '; end if;
  if ss->>'suburb' = 'Rbvale' and ss->'suburbs' = '["Rbvale","Rbacre","Rbhill","Rbridge"]'::jsonb and ss->>'area' = 'Rbvale, Rbacre, Rbhill and Rbridge'
     and ss->>'from' = to_char(fd, 'YYYY-MM-DD') and ss->>'to' = to_char(td, 'YYYY-MM-DD') and not ss ? 'month'
  then out := out || 'joined: its own suburb first, the rest alphabetical, once each, from ' || (ss->>'from') || ' to ' || (ss->>'to') || '; ';
  else out := out || 'JOINED OR WINDOW WRONG: ' || left(coalesce((ss - 'rows')::text, 'none'), 300) || '; '; end if;
  select string_agg(e->>'address', '|' order by i) into x from jsonb_array_elements(ss->'rows') with ordinality as q(e, i);
  if x = 'RB-TODAY, Rbvale|RB-A, Rbhill|RB-B, Rbhill|RB-RIDGE, Rbridge|RB-ACRE, Rbacre|RB-EDGE-IN, Rbvale'
  then out := out || 'the past year newest first (same day by address): today and 12 months ago in, a day older out, a future date out, never-mix and other groups out; ';
  else out := out || 'ROWS WRONG: ' || coalesce(x, 'none') || '; '; end if;
  if ss->'rows'->0 = jsonb_build_object('suburb', 'Rbvale', 'sold_on', td, 'price', 600000, 'address', 'RB-TODAY, Rbvale', 'bedrooms', 3, 'bathrooms', 1, 'source', 'reinz')
     and position('RB-TYPE' in ss::text) = 0 and position('source_ref' in ss::text) = 0 and position('property_type' in ss::text) = 0 and position('"id"' in ss::text) = 0
  then out := out || 'each sale''s drawn fields only; '; else out := out || 'A SALE HOLDS MORE THAN IT DRAWS: ' || left((ss->'rows'->0)::text, 200) || '; '; end if;
  ss := public.appraisal_snapshot_build(aid2, null)->'content'->'suburbSales';
  if ss->'suburbs' = '["Rbloner"]'::jsonb and ss->>'area' = 'Rbloner' and jsonb_array_length(ss->'rows') = 1 then out := out || 'a suburb in no group: itself alone; ';
  else out := out || 'LONE SUBURB WRONG: ' || left(coalesce(ss::text, 'none'), 200) || '; '; end if;
  j := public.appraisal_snapshot_build(aid3, null)->'content';
  if not j ? 'suburbSales' then out := out || 'no suburb set: no section; '; else out := out || 'A SECTION WITH NO SUBURB; '; end if;
  update public.appraisal_views set setup = jsonb_build_object('v', 1, 'suburb', chr(160) || E'\t ') where id = aid3;
  j := public.appraisal_snapshot_build(aid3, null)->'content';
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  ss := public.agent_appraisal_suburb_sales(aid3);
  execute 'reset role';
  if not j ? 'suburbSales' and ss is null then out := out || 'a suburb of only spaces: no section, and nothing for the live page; '; else out := out || 'A BLANK SUBURB DREW A SECTION; '; end if;
  -- the empty case: no sales in the window, rows []
  update public.appraisal_views set setup = '{"v":1,"suburb":"Rbempty"}' where id = aid2;
  ss := public.appraisal_snapshot_build(aid2, null)->'content'->'suburbSales';
  if ss->'rows' = '[]'::jsonb and ss->>'area' = 'Rbempty' then out := out || 'nothing held: rows empty; '; else out := out || 'EMPTY WRONG: ' || left(coalesce(ss::text, 'none'), 200) || '; '; end if;

  -- ── through Send, as Tim: the sealed copy holds the same ──
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'RB year', body);
  sid := (j->>'snapshot_id')::uuid;
  execute 'reset role';
  select content->'suburbSales' into ss from public.appraisal_snapshots where id = sid;
  if ss->>'area' = 'Rbvale, Rbacre, Rbhill and Rbridge' and jsonb_array_length(ss->'rows') = 6 then out := out || 'Send seals the past year and the joined suburbs; ';
  else out := out || 'SEND SEALED SOMETHING ELSE: ' || left(coalesce((ss - 'rows')::text, 'none'), 200) || '; '; end if;
  -- a vendor or anon still can't build a copy
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', '{"email":"rb-owner@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}', true);
  begin perform public.appraisal_snapshot_build(aid, null); out := out || 'A VENDOR CALLED THE SNAPSHOT BUILD; '; exception when insufficient_privilege then out := out || 'vendor: no snapshot build; '; end;
  begin perform public.agent_appraisal_suburb_sales(aid); out := out || 'A VENDOR READ THE SALES; '; exception when others then out := out || 'vendor: no sales read (' || sqlerrm || '); '; end;
  begin perform public.appraisal_suburb_sales('Rbvale'); out := out || 'A VENDOR CALLED THE SALES FUNCTION; '; exception when insufficient_privilege then out := out || 'vendor: no sales function; '; end;
  execute 'reset role';
  execute 'set local role anon';
  begin perform public.appraisal_snapshot_build(aid, null); out := out || 'ANON CALLED THE SNAPSHOT BUILD; '; exception when insufficient_privilege then out := out || 'anon: no snapshot build; '; end;
  begin perform public.agent_appraisal_suburb_sales(aid); out := out || 'ANON READ THE SALES; '; exception when insufficient_privilege then out := out || 'anon: no sales read; '; end;
  execute 'reset role';

  raise exception 'ROLLBACK %', out;
end $t$;
