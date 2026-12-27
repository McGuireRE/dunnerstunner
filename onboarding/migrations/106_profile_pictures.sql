-- 106 (holding number: the next free one is taken at go-live). A CIRCLE PICTURE AND A FULL-WIDTH HEADER ON EVERY PERSON AND PROPERTY
-- (Tim, 25 December 2026, 2:38pm: "in the same manner as the appraisal header. Make it image and video compatible").
-- Brief: onboarding/ONE-PROFILE-PLAN.md, part 5. Written ahead of the screens; NOT applied anywhere but a local copy. Goes live with 105.
-- Needs 099 (crm_contacts.card_doc_id, agent_person_card), 082 (property_documents.position) and 097 (double_known) live first.
--
--   property_documents.video_path/_mime/_bytes   a photo that moves: the row is an ordinary photo (the video's still, with its preview), and the
--                              video sits beside it. So order, previews, tiles, lists, joins and Remove all work as for any photo, and whatever
--                              doesn't play videos shows the still. Set once, by agent_photo_video. guard_property_document is not touched.
--   profile-video              private bucket: MP4, WebM or MOV up to 50 MB (as the appraisal's). Tim only; nothing is overwritten or deleted.
--   crm_contacts.picture_look, home_looks.look   what Tim picked: {circle: {...}, header: {...}}, each {doc} or {clip} (the Header
--                              library's, header only) or {none: true}, with where it sits: x, y, zoom, bright. Empty means "Choose for me".
--                              A person's circle is still 099's card_doc_id ("Use as their picture"); picture_look only says where it sits.
--                              A home's sits in a table of its own, which only the functions here can read: a vendor can read the whole row of their
--                              own property, so it can't be a column there.
--   person_card_look           trigger: choosing a person's picture anywhere clears an older "Show none" or position for the circle.
--   person_pics, home_pics     (internal) what shows now. Read only while the picked file is still theirs and not removed; else as if not picked. A
--                              Header library clip already in use carries on if it is archived later, as on an appraisal.
--   agent_profile_pics, agent_profile_picture, agent_profile_circles, agent_photo_video   Tim's.
-- Additive. No row is written when it is applied, and no existing policy or trigger changes. One function changes: 097's double_known gains a line for
-- home_looks, or joining two homes would stop. A pick is never sealed, sent or shown to a client.
-- Undo: the old page first; then drop the triggers guard_photo_video and person_card_look, then the new functions. The columns, home_looks, its line in
-- double_known, the bucket, its policies and its files stay, and this file can be applied again after that.

-- a moment's lock on photos, people and homes: give up after 5 seconds rather than let other work queue behind it
set local lock_timeout = '5s';

-- ── 1. A video beside its photo ──────────────────────────────────────────────────────────────────────────────────────────────────────
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('profile-video', 'profile-video', false, 52428800, array['video/mp4', 'video/webm', 'video/quicktime']) on conflict (id) do nothing;
drop policy if exists profile_video_agent_read on storage.objects;
create policy profile_video_agent_read on storage.objects for select to authenticated using (bucket_id = 'profile-video' and public.is_agent());
drop policy if exists profile_video_agent_add on storage.objects;
create policy profile_video_agent_add on storage.objects for insert to authenticated with check (bucket_id = 'profile-video' and public.is_agent()
  and name ~ '^(people|properties)/[0-9a-f-]{36}/photos/[0-9a-f-]{36}\.(mp4|webm|mov)$');

alter table public.property_documents add column if not exists video_path text, add column if not exists video_mime text, add column if not exists video_bytes bigint;
comment on column public.property_documents.video_path is '106: the video this photo is the still of, in profile-video, under the photo''s own name. Set once (agent_photo_video).';

-- its type and size are read from storage, never taken from the page
create function public.guard_photo_video() returns trigger language plpgsql security definer set search_path = public as $$
declare o record; ext text;
begin
  if tg_op = 'UPDATE' and old.video_path is not null then
    if new.video_path is distinct from old.video_path or new.video_mime is distinct from old.video_mime or new.video_bytes is distinct from old.video_bytes then raise exception 'A video, once filed, never changes. Add a new one instead'; end if;
    return new;
  end if;
  if new.video_path is null then new.video_mime := null; new.video_bytes := null; return new; end if;
  if new.kind is distinct from 'Photo' or new.source <> 'uploaded' or new.bucket <> 'property-files' or new.path !~ '/photos/[^/]+\.jpg$' then raise exception 'A video goes with its own still photo'; end if;
  select x.metadata->>'mimetype' mime, (x.metadata->>'size')::bigint size into o from storage.objects x where x.bucket_id = 'profile-video' and x.name = new.video_path limit 1;
  if o.mime is null then raise exception 'The video hasn''t arrived yet'; end if;
  ext := case o.mime when 'video/mp4' then '.mp4' when 'video/webm' then '.webm' when 'video/quicktime' then '.mov' end;
  if ext is null then raise exception 'Videos must be MP4, WebM or MOV'; end if;
  if new.video_path is distinct from regexp_replace(new.path, '\.jpg$', '') || ext then raise exception 'A video is stored beside its photo'; end if;
  if coalesce(o.size, 0) <= 0 or o.size > 52428800 then raise exception 'Videos can be up to 50 MB'; end if;
  new.video_mime := o.mime; new.video_bytes := o.size;
  return new;
end $$;
create trigger guard_photo_video before insert or update of video_path, video_mime, video_bytes on public.property_documents for each row execute function public.guard_photo_video();

-- file the video of a photo already filed (agent_repo_add or agent_repo_add_person, with the still). Sent twice, it is filed once
create function public.agent_photo_video(p_doc uuid, p_path text) returns jsonb language plpgsql security definer set search_path = public as $$
declare d public.property_documents;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into d from public.property_documents where id = p_doc for no key update;
  if d.id is null or d.archived_at is not null then raise exception 'Picture not found'; end if;
  if nullif(p_path, '') is null then raise exception 'The video hasn''t arrived yet'; end if;
  if d.video_path = p_path then return jsonb_build_object('id', d.id, 'existing', true); end if;
  update public.property_documents set video_path = p_path where id = d.id;
  return jsonb_build_object('id', d.id, 'existing', false);
end $$;

-- ── 2. What Tim picked ───────────────────────────────────────────────────────────────────────────────────────────────────────────────
alter table public.crm_contacts add column if not exists picture_look jsonb not null default '{}'::jsonb check (jsonb_typeof(picture_look) = 'object');
create table if not exists public.home_looks (
  property_id uuid primary key references public.properties(id),
  look jsonb not null default '{}'::jsonb check (jsonb_typeof(look) = 'object')
);
alter table public.home_looks enable row level security;   -- no policy: only the functions below
revoke all on public.home_looks from public, anon, authenticated;
comment on table public.home_looks is '106: which pictures Tim picked for a home''s circle and header. Only agent_profile_picture writes it. A client never reads it.';
-- 097's list of everything that points at a home: when two homes are joined, the kept home's picks stay and the other's stay on the one that went
do $k$ declare def text; ln text := E'from (values\n    (''home'', ''home_looks.property_id'', ''stays'', ''which pictures head its page; the home kept keeps its own''),';
begin
  if to_regprocedure('public.double_known(text)') is null then raise exception '106: put 097 (Data care) live first, so its joins know about home_looks'; end if;
  def := pg_get_functiondef('public.double_known(text)'::regprocedure);
  if def like '%home_looks.property_id%' then return; end if;
  if (length(def) - length(replace(def, 'from (values', ''))) <> length('from (values') then raise exception '106: double_known isn''t the shape it was written for'; end if;
  execute replace(def, 'from (values', ln);
end $k$;

create function public.person_card_look() returns trigger language plpgsql set search_path = public as $$
begin new.picture_look := new.picture_look - 'circle'; return new; end $$;
create trigger person_card_look before update of card_doc_id on public.crm_contacts for each row when (new.card_doc_id is not null and new.card_doc_id is distinct from old.card_doc_id) execute function public.person_card_look();

-- ── 3. What shows now (internal) ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- one picture, as the page draws it: the file, its preview, its video if it has one, and where it sits. auto: Tim hasn't picked it
create function public.pic_json(p_doc uuid, p_look jsonb, p_auto boolean) returns jsonb language sql stable set search_path = public as $$
  select jsonb_strip_nulls(jsonb_build_object('doc', d.id, 'path', d.path, 'thumb', d.thumb_path, 'video', d.video_path, 'video_mime', d.video_mime, 'video_bytes', d.video_bytes, 'auto', p_auto))
      || coalesce((select jsonb_object_agg(e.key, e.value) from jsonb_each(p_look) e where e.key in ('x', 'y', 'zoom', 'bright') and not p_auto), '{}'::jsonb)
    from public.property_documents d where d.id = p_doc
$$;
create function public.pic_clip_json(p_clip uuid, p_look jsonb) returns jsonb language sql stable set search_path = public as $$
  select jsonb_strip_nulls(jsonb_build_object('clip', h.id, 'path', h.path, 'still', h.still_path, 'video_mime', h.mime_type, 'video_bytes', h.size_bytes, 'credit', h.credit, 'auto', false))
      || coalesce((select jsonb_object_agg(e.key, e.value) from jsonb_each(p_look) e where e.key in ('x', 'y', 'zoom', 'bright')), '{}'::jsonb)
    from public.header_clips h where h.id = p_clip
$$;
-- a photo or screenshot of this home, not removed, with a preview
create function public.home_pic_fits(p_property uuid, p_doc uuid) returns boolean language sql stable set search_path = public as $$
  select exists (select 1 from public.property_documents d where d.id = p_doc and d.property_id = p_property and d.archived_at is null and d.thumb_path is not null and d.source = 'uploaded'
    and d.kind in ('Photo', 'Post or listing screenshot'))
$$;
-- circle: the one picked; else the picture picked for its open goal's card (063); else its first photo, in the home's one order (082), or the newest when it has none.
-- header: the one picked; else the first photo that isn't in the circle; else the photo that is. A screenshot is only a header if picked.
create function public.home_pics(p_property uuid) returns jsonb language plpgsql stable set search_path = public as $$
declare k jsonb; c jsonb; h jsonb; pics uuid[]; cd uuid; ca boolean := true; cj jsonb; hj jsonb; hd uuid; ord boolean;
begin
  k := coalesce((select x.look from public.home_looks x where x.property_id = p_property), '{}'::jsonb);
  if not exists (select 1 from public.properties p where p.id = p_property) then return jsonb_build_object('circle', null, 'header', null); end if;
  c := coalesce(k->'circle', '{}'::jsonb); h := coalesce(k->'header', '{}'::jsonb);
  -- a home he has put in order (082): that order. One he hasn't: the newest first, as its tile has always shown
  ord := exists (select 1 from public.property_documents d where d.property_id = p_property and d.kind = 'Photo' and d.source <> 'generated' and d.archived_at is null and d.position is not null);
  pics := array(select d.id from public.property_documents d where d.property_id = p_property and d.kind = 'Photo' and d.source = 'uploaded' and d.archived_at is null and d.thumb_path is not null
    order by d.position nulls last, case when ord then coalesce(d.taken_at, d.created_at) end, case when not ord then d.created_at end desc, d.created_at, d.id);
  if c ? 'doc' and public.home_pic_fits(p_property, (c->>'doc')::uuid) then cd := (c->>'doc')::uuid; ca := false;
  elsif not c ? 'none' then
    select public.lead_card_doc(l.id) into cd from public.leads l where l.property_id = p_property and l.kind = 'seller' and l.status = 'open' and public.lead_card_doc(l.id) is not null order by l.created_at desc, l.id limit 1;
    cd := coalesce(cd, pics[1]);
  end if;
  if cd is not null then cj := public.pic_json(cd, c, ca); end if;
  if h ? 'doc' and public.home_pic_fits(p_property, (h->>'doc')::uuid) then hj := public.pic_json((h->>'doc')::uuid, h, false);
  elsif h ? 'clip' then hj := public.pic_clip_json((h->>'clip')::uuid, h);
  end if;
  if hj is null and not h ? 'none' then
    select u.id into hd from unnest(pics) with ordinality u(id, n) where u.id is distinct from cd order by u.n limit 1;
    hd := coalesce(hd, pics[1]);
    if hd is not null then hj := public.pic_json(hd, '{}'::jsonb, true); end if;
  end if;
  return jsonb_build_object('circle', cj, 'header', hj);
end $$;
-- the homes a person's header may come from: the one they're selling first (their open goal), then ones they own now; never one in Removed
create function public.person_pic_homes(p_contact uuid) returns uuid[] language sql stable set search_path = public as $$
  select coalesce(array_agg(z.pid order by z.r, z.at desc, z.pid), '{}'::uuid[]) from (select y.pid, min(y.r) r, max(y.at) at from (
      select l.property_id pid, 1 r, l.created_at at from public.leads l where l.kind = 'seller' and l.status = 'open' and l.property_id is not null
        and exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = p_contact and x.part in ('owner', 'co_owner'))
      union all select x.property_id, 2, x.created_at from public.crm_property_links x where x.contact_id = p_contact and x.role = 'owner' and x.is_current) y
    where not public.property_is_removed(y.pid) group by y.pid) z
$$;
create function public.person_circle(p_contact uuid) returns jsonb language plpgsql stable set search_path = public as $$
declare c jsonb; d uuid;
begin
  select coalesce(x.picture_look->'circle', '{}'::jsonb) into c from public.crm_contacts x where x.id = p_contact;
  d := public.person_card_doc(p_contact);   -- 099
  if d is not null then return public.pic_json(d, case when c->>'doc' = d::text then c else '{}'::jsonb end, false); end if;
  if c ? 'none' then return null; end if;
  select x.id into d from public.property_documents x where x.contact_id = p_contact and x.kind = 'Photo' and x.archived_at is null and x.thumb_path is not null order by x.created_at desc, x.id limit 1;
  return case when d is not null then public.pic_json(d, '{}'::jsonb, true) end;
end $$;
-- header: the one picked (a file of theirs, a photo of a home of theirs, or a clip); else their home's header, marked with that home
create function public.person_pics(p_contact uuid) returns jsonb language plpgsql stable set search_path = public as $$
declare h jsonb; hj jsonb; homes uuid[] := public.person_pic_homes(p_contact); pid uuid;
begin
  select coalesce(x.picture_look->'header', '{}'::jsonb) into h from public.crm_contacts x where x.id = p_contact;
  if h ? 'doc' and (public.person_card_fits(p_contact, (h->>'doc')::uuid) or exists (select 1 from unnest(homes) u where public.home_pic_fits(u, (h->>'doc')::uuid))) then hj := public.pic_json((h->>'doc')::uuid, h, false);
  elsif h ? 'clip' then hj := public.pic_clip_json((h->>'clip')::uuid, h);
  end if;
  if hj is null and not h ? 'none' then
    foreach pid in array homes loop
      hj := public.home_pics(pid)->'header';
      if jsonb_typeof(hj) = 'object' then hj := hj || jsonb_build_object('auto', true, 'home', pid); exit; end if;
      hj := null;
    end loop;
  end if;
  return jsonb_build_object('circle', public.person_circle(p_contact), 'header', hj);
end $$;

-- ── 4. Tim's ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- one profile's two pictures, and what he picked. Exactly one of the two ids
create function public.agent_profile_pics(p_contact uuid, p_property uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if (p_contact is null) = (p_property is null) then raise exception 'One person or one property'; end if;
  if p_contact is not null then
    if not exists (select 1 from public.crm_contacts where id = p_contact and archived_at is null) then raise exception 'Person not found'; end if;
    return public.person_pics(p_contact) || jsonb_build_object('homes', to_jsonb(public.person_pic_homes(p_contact)), 'none', (select jsonb_build_object('circle', coalesce(c.picture_look->'circle' ? 'none', false), 'header', coalesce(c.picture_look->'header' ? 'none', false)) from public.crm_contacts c where c.id = p_contact));
  end if;
  if not exists (select 1 from public.properties where id = p_property) or public.property_is_removed(p_property) then raise exception 'Property not found'; end if;
  return public.home_pics(p_property) || jsonb_build_object('none', (select jsonb_build_object('circle', coalesce(k->'circle' ? 'none', false), 'header', coalesce(k->'header' ? 'none', false)) from (select (select x.look from public.home_looks x where x.property_id = p_property) k) z));
end $$;

-- pick one. p: {} or null, "Choose for me"; { none: true }; { doc, x, y, zoom, bright }; { clip, x, y, zoom, bright } (header only)
create function public.agent_profile_picture(p_contact uuid, p_property uuid, p_slot text, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare v jsonb := '{}'::jsonb; d uuid; cl uuid; k text; n numeric; lo numeric; hi numeric; cd uuid;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if (p_contact is null) = (p_property is null) then raise exception 'One person or one property'; end if;
  if p_slot is null or p_slot not in ('circle', 'header') then raise exception 'The circle or the header'; end if;
  p := coalesce(p, '{}'::jsonb);
  if jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  begin d := nullif(p->>'doc', '')::uuid; cl := nullif(p->>'clip', '')::uuid; exception when others then raise exception 'Picture not found'; end;
  if d is not null and cl is not null then raise exception 'Pick one picture'; end if;
  if cl is not null and p_slot = 'circle' then raise exception 'A Header library clip goes in the header'; end if;
  -- the row first, so what is checked is what is saved
  if p_contact is not null then
    perform public.contact_take(p_contact, false);
    select x.card_doc_id into cd from public.crm_contacts x where x.id = p_contact and x.archived_at is null;
    if not found then raise exception 'Person not found'; end if;
  else
    perform 1 from public.properties x where x.id = p_property for no key update;
    if not found or public.property_is_removed(p_property) then raise exception 'Property not found'; end if;
  end if;
  if d is not null then
    if p_contact is null then
      if not public.home_pic_fits(p_property, d) then raise exception 'That picture is not one of this home''s'; end if;
    elsif not (public.person_card_fits(p_contact, d) or (p_slot = 'header' and exists (select 1 from unnest(public.person_pic_homes(p_contact)) u where public.home_pic_fits(u, d)))) then
      raise exception 'That picture is not filed with them';
    end if;
    v := jsonb_build_object('doc', d);
  elsif cl is not null then
    if not exists (select 1 from public.header_clips h where h.id = cl and h.archived_at is null) then raise exception 'That clip is not in the Header library now'; end if;
    v := jsonb_build_object('clip', cl);
  elsif p->'none' = 'true'::jsonb then v := '{"none": true}'::jsonb;
  end if;
  if d is not null or cl is not null then
    foreach k in array array['x', 'y', 'zoom', 'bright'] loop
      if jsonb_typeof(p->k) = 'number' then
        n := (p->>k)::numeric; lo := case k when 'zoom' then 1 when 'bright' then 0.5 else 0 end; hi := case k when 'zoom' then 3 when 'bright' then 1.5 else 100 end;
        if n < lo or n > hi then raise exception 'That is further than the picture can move'; end if;
        v := v || jsonb_build_object(k, round(n, 2));
      end if;
    end loop;
  end if;
  if p_contact is not null then
    if p_slot = 'circle' and cd is distinct from d then perform public.agent_person_card(p_contact, d); end if;   -- 099: their picture everywhere, kept in their changes with Undo
    update public.crm_contacts c set picture_look = case when v = '{}'::jsonb then c.picture_look - p_slot else c.picture_look || jsonb_build_object(p_slot, v) end
     where c.id = p_contact and coalesce(c.picture_look->p_slot, '{}'::jsonb) is distinct from v;
    return public.person_pics(p_contact);
  end if;
  -- "Choose for me" where nothing was ever picked keeps nothing: no empty row for 107's Undo to take for something added since
  if v = '{}'::jsonb and not exists (select 1 from public.home_looks x where x.property_id = p_property) then return public.home_pics(p_property); end if;
  insert into public.home_looks as x (property_id, look) values (p_property, case when v = '{}'::jsonb then v else jsonb_build_object(p_slot, v) end)
    on conflict (property_id) do update set look = case when v = '{}'::jsonb then x.look - p_slot else x.look || jsonb_build_object(p_slot, v) end where coalesce(x.look->p_slot, '{}'::jsonb) is distinct from v;
  return public.home_pics(p_property);
end $$;

-- every circle at once, for the tiles on Leads, People and Properties: only those with one, by id
create function public.agent_profile_circles() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return jsonb_build_object(
    'people', (select coalesce(jsonb_object_agg(q.id, q.j), '{}'::jsonb) from (select c.id, public.person_circle(c.id) j from public.crm_contacts c
        where c.archived_at is null and exists (select 1 from public.property_documents d where d.contact_id = c.id and d.archived_at is null)) q where q.j is not null),
    'homes', (select coalesce(jsonb_object_agg(q.id, q.j), '{}'::jsonb) from (select p.id, nullif(public.home_pics(p.id)->'circle', 'null'::jsonb) j from public.properties p
        where not public.property_is_removed(p.id) and exists (select 1 from public.property_documents d where d.property_id = p.id and d.archived_at is null)) q where q.j is not null));
end $$;

revoke all on function public.guard_photo_video(), public.person_card_look(), public.pic_json(uuid, jsonb, boolean), public.pic_clip_json(uuid, jsonb), public.home_pic_fits(uuid, uuid), public.home_pics(uuid), public.person_pic_homes(uuid),
  public.person_circle(uuid), public.person_pics(uuid) from public, anon, authenticated;
revoke all on function public.agent_photo_video(uuid, text), public.agent_profile_pics(uuid, uuid), public.agent_profile_picture(uuid, uuid, text, jsonb), public.agent_profile_circles() from public, anon;
grant execute on function public.agent_photo_video(uuid, text), public.agent_profile_pics(uuid, uuid), public.agent_profile_picture(uuid, uuid, text, jsonb), public.agent_profile_circles() to authenticated;
