-- 074: an appraisal is valid until the date Tim sets when he sends it, six weeks unless he chooses another (onboarding/VALIDITY-PLAN.md;
-- Tim, 23 December 2026). It replaces the fixed three months of 28 November 2026 for copies sent from now on. Written and tested on the
-- local stand-in only (tests/appraisal-validity-rollback.js); NOT applied.
--
-- Additive. No new table, column, policy, trigger or index. No stored row changes, and the seal is as it was: appraisal_seal_text and
-- appraisal_seal_of are untouched, so every copy sealed before still gives its own fingerprint.
--   content.valid_until      a copy sent from now on carries the last New Zealand day it is valid ('YYYY-MM-DD') inside its sealed content.
--                            Only agent_appraisal_send writes it. appraisal_snapshot_build (066) is unchanged: it is a whitelist that never
--                            draws it from an appraisal's own wording, set-up or figures, nor from the page's other extras.
--   appraisal_ends_at        new, internal (callable by nobody): the moment a copy goes out of date. With valid_until: midnight in New
--                            Zealand as the next day starts (the zone handles daylight saving). Without it (sent before this): three
--                            months from its sealing, appraisal_expires_at (037), which is unchanged. The one place the rule lives in the
--                            database; the portal's apEndsAt matches it.
--   agent_appraisal_send     from its newest body (037; md5 of pg_get_functiondef 3662265d36ab22936a7cec04e9f01601), same signature:
--                            reads p_extras.validUntil, checks it, and seals it. Missing: six weeks (42 days) from today in New Zealand.
--   vendor_appraisal_read    from 070 (0e02fdc02b9d1b792532978ce931823e): both expires_at values come from appraisal_ends_at.
--   vendor_appraisal_ask_update   from 037 (86824c1707251767fbb33b2f9920757d): both "still current" checks use appraisal_ends_at.
--   agent_appraisal_seal_check    from 037 (84f7e79afc2c74fd80a9922c67a24987): expires_at comes from appraisal_ends_at.
-- Everything else in the four replaced functions is word for word as before; create or replace keeps their owner, grants, security
-- definer and search_path. It doesn't depend on 073.

-- the moment a sent copy goes out of date (see above)
create function public.appraisal_ends_at(p_sealed_at timestamptz, p_content jsonb) returns timestamptz
language sql stable set search_path = public as $$
  select case when p_content->>'valid_until' ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
              then ((p_content->>'valid_until')::date + 1)::timestamp at time zone 'Pacific/Auckland'
              else public.appraisal_expires_at(p_sealed_at) end
$$;
revoke all on function public.appraisal_ends_at(timestamptz, jsonb) from public, anon, authenticated;

-- send (037), with how long it is valid for: the lines marked 074
create or replace function public.agent_appraisal_send(p_id uuid, p_recipients text[], p_subject text, p_body text, p_extras jsonb default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.appraisal_views; built jsonb; chain uuid; ver int; sid uuid; mid uuid; em text; nm text; rec jsonb := '[]'::jsonb; ems text[] := '{}'; prob text;
  sealed timestamptz; files jsonb; pths jsonb; missing text;
  nzd date; vd date;   -- 074: today in New Zealand, and the last day this copy is valid
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into r from public.appraisal_views where id = p_id for update;
  if not found then raise exception 'Appraisal not found'; end if;
  if r.status = 'sent' then raise exception 'This appraisal has already been sent. To change it, make an updated version'; end if;
  if not (r.setup ? 'v') then raise exception 'Only an appraisal written from its set-up page can be sent'; end if;
  if r.property_id is null then raise exception 'This appraisal isn''t on a property file, so there is no one to send it to'; end if;
  if (case when jsonb_typeof(r.fields->'ranges') = 'array' then jsonb_array_length(r.fields->'ranges') else 0 end) = 0 then raise exception 'Add your price range on the set-up page first'; end if;
  if coalesce(array_length(p_recipients, 1), 0) = 0 then raise exception 'Choose who it goes to'; end if;
  if array_length(p_recipients, 1) > 10 then raise exception 'At most 10 people at once'; end if;
  foreach em in array p_recipients loop
    em := lower(btrim(coalesce(em, '')));
    if em = '' or em = any(ems) then continue; end if;
    select nullif(btrim(coalesce(nullif(pp.pref_name, ''), pp.legal_name)), '') into nm from public.property_people pp
     where pp.property_id = r.property_id and pp.role in ('owner', 'contact') and pp.email <> '' and lower(pp.email) = em order by pp.position limit 1;
    if not found then
      select nullif(btrim(pl.contact_name), '') into nm from public.prelistings pl join public.properties p on p.id = pl.property_id
       where pl.property_id = r.property_id and pl.status <> 'closed' and pl.created_at >= coalesce(p.cycle_at, '-infinity'::timestamptz)
         and lower(pl.contact_email) = em order by pl.created_at desc limit 1;
      if not found then raise exception '% isn''t an owner or contact on this property. Add them to the property file first', em; end if;
    end if;
    ems := ems || em; rec := rec || jsonb_strip_nulls(jsonb_build_object('email', em, 'name', nm));
  end loop;
  if jsonb_array_length(rec) = 0 then raise exception 'Choose who it goes to'; end if;
  if length(btrim(coalesce(p_subject, ''))) = 0 then raise exception 'Add a subject'; end if;
  if position('[the appraisal link]' in coalesce(p_body, '')) = 0 then raise exception 'Keep [the appraisal link] in the email: it becomes their link when it goes'; end if;
  prob := public.appraisal_wording_problem(jsonb_build_array(p_subject, p_body));
  if prob <> '' then raise exception 'The email: %', prob; end if;
  if p_body ~ '\[Tim to [^]]*\]' then raise exception 'Fill or delete the marked blanks in the email first'; end if;

  -- 074: how long it is valid for: the date Tim saw on the Send page (p_extras.validUntil, a New Zealand day), or six weeks from today when
  -- the page sent none (a page loaded before this change). One that isn't a real date, isn't after today, or is over 12 months away is
  -- refused, and nothing is sent.
  nzd := (now() at time zone 'Pacific/Auckland')::date;
  vd := nzd + 42;
  if jsonb_typeof(p_extras) = 'object' and p_extras ? 'validUntil' then
    if jsonb_typeof(p_extras->'validUntil') is distinct from 'string' or (p_extras->>'validUntil') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
       or not pg_input_is_valid(p_extras->>'validUntil', 'date') then
      raise exception 'Choose the date this appraisal is valid until';
    end if;
    vd := (p_extras->>'validUntil')::date;
    if vd <= nzd then raise exception 'The valid until date has to be after today. Choose a later date'; end if;
    if vd > (nzd + interval '12 months')::date then raise exception 'The valid until date can be at most 12 months away. Choose an earlier date'; end if;
  end if;

  built := public.appraisal_snapshot_build(r.id, p_extras);
  built := jsonb_set(built, '{content,valid_until}', to_jsonb(to_char(vd, 'YYYY-MM-DD')));   -- 074: sealed inside the copy; set here and nowhere else
  -- {{reach}} in Tim's wording (the sealed sections, figures and comparables, his ticked "how it compares" among them, or his set-up)
  -- while the contact being sealed has no way to reach him (Call, Text and Email all off): the contact line would come out as nothing,
  -- so the send is refused in the set-up page's own words (appraisal-core.js REACH_OFF), even from a page loaded before a switch went off
  if public.appraisal_reach_off(built->'content'->'site')
     and position('{{reach}}' in jsonb_build_array(built->'content'->'sections', built->'content'->'fields', built->'content'->'comps', r.setup)::text) > 0 then
    raise exception '%', 'Your contact line ({{reach}}) is in your wording, but Call, Text and Email are all switched off. Turn one on in your settings, or take {{reach}} out.';
  end if;
  -- the copy's wording is limited to 2 MB (photos and videos are files, not counted): said plainly, not as the table's check
  if length((built->'content')::text) > 2000000 then
    raise exception 'This appraisal is too long to send (its wording is over 2 MB). Shorten or remove some sections, then send again';
  end if;
  chain := public.appraisal_chain_of(r.id);
  select coalesce(max(version), 0) + 1 into ver from public.appraisal_snapshots where chain_id = chain;
  -- sealed now: each listed file as storage holds it (size and storage's checksum), and the fingerprint over the whole. An empty entry is
  -- never sealed, and a listed file missing from storage stops the send, named, so nothing is sealed that isn't there.
  select coalesce(jsonb_agg(p order by i), '[]'::jsonb) into pths from jsonb_array_elements(built->'paths') with ordinality as e(p, i)
   where coalesce(p->>'bucket', '') <> '' and coalesce(p->>'path', '') <> '';
  select p->>'path' into missing from jsonb_array_elements(pths) p
   where not exists (select 1 from storage.objects o where o.bucket_id = p->>'bucket' and o.name = p->>'path') limit 1;
  if missing is not null then
    raise exception 'A file in this appraisal is missing: %. Upload it again or take it out, then send again', regexp_replace(missing, '^.*/', '');
  end if;
  sealed := now();
  select coalesce(jsonb_agg(jsonb_build_object('bucket', p->>'bucket', 'path', p->>'path', 'size', o.metadata->'size', 'etag', o.metadata->'eTag') order by i), '[]'::jsonb) into files
    from jsonb_array_elements(pths) with ordinality as e(p, i)
    join storage.objects o on o.bucket_id = p->>'bucket' and o.name = p->>'path';
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, paths, recipients, left_out, sent_by, sealed_at, files, seal_sha256)
    values (r.id, chain, r.property_id, ver, built->'content', pths, rec, built->'left_out', coalesce(auth.jwt()->>'email', 'agent'),
      sealed, files, public.appraisal_seal_of(ver, sealed, built->'content', files, rec, coalesce(auth.jwt()->>'email', 'agent')))
    returning id into sid;
  insert into public.appraisal_mail (snapshot_id, to_addr, subject, body, made_by)
    values (sid, ems, btrim(p_subject), p_body, coalesce(auth.jwt()->>'email', 'agent')) returning id into mid;
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail, notified_at, seen_at, seen_by)
    values (sid, chain, r.property_id, 'sent', coalesce(auth.jwt()->>'email', 'agent'), jsonb_build_object('version', ver, 'to', jsonb_array_length(rec)), now(), now(), coalesce(auth.jwt()->>'email', 'agent'));
  -- 'sent' only here, and only for this statement: the setting is put back before anything else in the transaction runs
  perform set_config('app.appraisal_send', 'on', true);
  update public.appraisal_views set status = 'sent' where id = r.id;
  perform set_config('app.appraisal_send', '', true);
  return jsonb_build_object('snapshot_id', sid, 'chain_id', chain, 'version', ver, 'mail_id', mid, 'recipients', rec, 'left_out', built->'left_out',
    'sealed_at', sealed, 'seal_sha256', (select seal_sha256 from public.appraisal_snapshots where id = sid));
end $$;

-- the vendor's view (070), its two expires_at values from appraisal_ends_at (074)
create or replace function public.vendor_appraisal_read(p_id uuid, p_version integer default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare chain uuid; sid uuid; nid uuid; s public.appraisal_snapshots; n public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); ev bigint; plan jsonb; pl uuid;
  vn integer;   -- 070: this visit's number for this person on this appraisal
begin
  if auth.uid() is null or em = '' then raise exception 'Not found'; end if;
  chain := public.appraisal_chain_of(p_id);
  if exists (select 1 from public.appraisal_snapshots where id = p_id) then sid := p_id;
  elsif p_version is not null then select id into sid from public.appraisal_snapshots where chain_id = chain and version = p_version;
  else sid := public.appraisal_vendor_newest(chain); end if;
  if sid is null or not public.appraisal_vendor_ok(sid) then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = sid;
  nid := public.appraisal_vendor_newest(s.chain_id);
  select * into n from public.appraisal_snapshots where id = nid;
  -- 070: once per visit (all of one person's opens of this appraisal, any version, within an hour), even when two reads arrive together
  perform pg_advisory_xact_lock(hashtextextended('appraisal_visit:' || s.chain_id::text || ':' || em, 0));   -- 070
  if not exists (select 1 from public.appraisal_events e where e.chain_id = s.chain_id and e.actor = em and e.kind = 'opened' and e.at > now() - interval '1 hour') then   -- 070
    select count(*) + 1 into vn from public.appraisal_events e where e.chain_id = s.chain_id and e.actor = em and e.kind = 'opened';   -- 070
    insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail) values (s.id, s.chain_id, s.property_id, 'opened', em, jsonb_build_object('version', s.version, 'visit', vn))   -- 070
      returning id into ev;   -- 070
  end if;   -- 070
  select p.plan into plan from public.appraisal_vendor_plans p where p.chain_id = s.chain_id and p.email = em and p.superseded_at is null;
  select pl2.id into pl from public.prelistings pl2 join public.properties p on p.id = pl2.property_id
   where pl2.property_id = s.property_id and pl2.status <> 'closed' and pl2.created_at >= coalesce(p.cycle_at, '-infinity'::timestamptz)
     and lower(pl2.contact_email) = em and pl2.appraisal_id is not null and public.appraisal_chain_of(pl2.appraisal_id) = s.chain_id order by pl2.created_at desc limit 1;
  return jsonb_build_object('snapshot_id', s.id, 'chain_id', s.chain_id, 'version', s.version, 'sent_at', s.sent_at, 'sealed_at', s.sealed_at, 'seal_sha256', s.seal_sha256,
    'expires_at', public.appraisal_ends_at(s.sealed_at, s.content), 'content', s.content, 'plan', plan, 'prelisting_id', pl, 'event_id', ev,
    'asked', exists (select 1 from public.appraisal_events e where e.snapshot_id = s.id and e.kind = 'update_asked' and e.actor = em),
    'newest', jsonb_build_object('snapshot_id', n.id, 'version', n.version, 'sent_at', n.sent_at, 'expires_at', public.appraisal_ends_at(n.sealed_at, n.content)));
end $$;

-- "Ask for an updated report" (037): once the copy is out of date, by appraisal_ends_at (074)
create or replace function public.vendor_appraisal_ask_update(p_snapshot uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; n public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); ev bigint;
begin
  if auth.uid() is null or em = '' or not public.appraisal_vendor_ok(p_snapshot) then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  if now() < public.appraisal_ends_at(s.sealed_at, s.content) then raise exception 'This appraisal is still current'; end if;
  -- an old version, when a newer one sent to them is still current: that newer one is their answer
  select * into n from public.appraisal_snapshots where id = public.appraisal_vendor_newest(s.chain_id);
  if n.version > s.version and now() < public.appraisal_ends_at(n.sealed_at, n.content) then
    raise exception 'There''s a newer version of this appraisal, which is still current';
  end if;
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail) values (s.id, s.chain_id, s.property_id, 'update_asked', em, jsonb_build_object('version', s.version))
    on conflict (snapshot_id, actor) where kind = 'update_asked' do nothing returning id into ev;
  return jsonb_build_object('event_id', ev, 'asked', true);
end $$;

-- "Check the seal" (037), its expires_at from appraisal_ends_at (074)
create or replace function public.agent_appraisal_seal_check(p_snapshot uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare s public.appraisal_snapshots; now_sha text; chg jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  if not found then raise exception 'Not found'; end if;
  now_sha := public.appraisal_seal_of(s.version, s.sealed_at, s.content, s.files, s.recipients, s.sent_by);
  select coalesce(jsonb_agg(jsonb_build_object('bucket', f->>'bucket', 'path', f->>'path', 'status', case when o.id is null then 'gone' else 'changed' end) order by i), '[]'::jsonb) into chg
    from jsonb_array_elements(s.files) with ordinality as e(f, i)
    left join storage.objects o on o.bucket_id = f->>'bucket' and o.name = f->>'path'
   where o.id is null or (o.metadata->>'size') is distinct from (f->>'size') or (o.metadata->>'eTag') is distinct from (f->>'etag');   -- as text: a JSON null and a missing key are the same
  return jsonb_build_object('ok', now_sha = s.seal_sha256, 'stored', s.seal_sha256, 'computed', now_sha, 'version', s.version, 'sealed_at', s.sealed_at,
    'expires_at', public.appraisal_ends_at(s.sealed_at, s.content), 'files', s.files, 'files_ok', jsonb_array_length(chg) = 0, 'files_changed', chg,
    'seal_text', public.appraisal_seal_text(s.version, s.sealed_at, s.content, s.files, s.recipients, s.sent_by));
end $$;
