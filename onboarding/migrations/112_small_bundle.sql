-- 112: a small bundle (Tim, 10:51am NZDT 28 December 2026, "1 and 2 yes" to "Shall I build it?"). NOT applied. The brief: SMALL-BUNDLE-PLAN.md.
--   1. "Save my contact" on the sales report: a contact card a phone can keep, read from About and contact each time, so nothing is typed twice.
--      Five boxes join About and contact, as the portal held none of them: his role, his company, the office address (its one home), his website
--      and his Facebook page. contact_card_public gathers the card, for the contact-card function only (fn/contact_card.ts). The public profile
--      (site_profile_public) is unchanged, as an appraisal seals what it says. report_look tells the report's page whether there is a card.
--   2. Joining two goals (double_plan): when the step on the one that goes is the sales report's own reminder, the page says it is ticked off, which is
--      what happens (069's report_trail_stop, as the goal closes), and no longer that it goes in the notes.
--   3. "Same person" on a lead (lead_person_join) carries the higher standing and the earlier day to the one kept, as Possible doubles does, so
--      the goal it is about never loses "I've connected". person_join_take holds the kept one's goals for it, wherever the question came from.
--      Not covered, as before: a newer record with no goal at all, as nothing of it goes through here.
-- Changed lines say 112. The five functions are otherwise word for word the live ones (read 28 December 2026); create or replace keeps owner and grants.
-- LOCKS: nothing new is waited for. The rows 3 writes are taken by person_join_take (Same person) or double_take (Possible doubles) before anything is changed.
-- UNDO: the page first, then the old text of the five (tests/small-bundle-undo.sql). The columns can stay: nothing else reads them.

set local lock_timeout = '5s';
do $x$ begin
  if md5(pg_get_functiondef('public.lead_person_join(uuid,uuid,uuid)'::regprocedure)) <> 'fbebbc010e032d9da2f4799ea03fd8ec'
     or md5(pg_get_functiondef('public.person_join_take(uuid)'::regprocedure)) <> 'eeee24b55f9fadcffcab494bfbd7ddca'
     or md5(pg_get_functiondef('public.double_plan(text,uuid,uuid)'::regprocedure)) <> '1a11b145a4a9bd80fcb0531fd41051b1'
     or md5(pg_get_functiondef('public.agent_site_profile_save(jsonb)'::regprocedure)) <> 'dcb125f0bb461b3ef5dbb348ecf9a176'
     or md5(pg_get_functiondef('public.report_look()'::regprocedure)) <> '4428cb77119f10e0726382bca0e640bd' then
    raise exception 'A function this migration replaces has changed since it was written. Bring its new lines in first';
  end if;
end $x$;

-- ── 1. The contact card ──
alter table public.site_profile
  add column role text not null default '' check (length(role) <= 80),
  add column company text not null default '' check (length(company) <= 80),
  add column office text not null default '' check (length(office) <= 200),
  add column website text not null default '' check (length(website) <= 200),
  add column facebook text not null default '' check (facebook = '' or facebook ~ '^[A-Za-z0-9.]{3,50}$');
comment on column public.site_profile.office is '112: the office address, in one line. Its one home: read it from here.';
-- as Tim gave them for the card (2:50pm to 2:53pm, 23 December 2026); all five are his to change on About and contact
update public.site_profile set role = 'Real Estate Agent', company = 'McGuire Real Estate', office = 'Ground Floor, 49 Water Street, Central Dunedin 9016', website = 'mcguire.co.nz', facebook = 'mcguirerealestatenz' where id;

create function public.site_card_line(p text) returns text language sql immutable set search_path = public as $$ select btrim(regexp_replace(regexp_replace(coalesce(p, ''), '[[:cntrl:]]', ' ', 'g'), '\s+', ' ', 'g')) $$;

-- off means off: the phone, the email and each message app as site_profile_public gives them. With no name, or neither a phone nor an email, there is no card
create function public.contact_card_public() returns jsonb language sql stable security definer set search_path = public as $$
  select case when btrim(s.name) <> '' and (p->>'phone' <> '' or p->>'email' <> '') then jsonb_build_object('name', p->>'name', 'role', s.role, 'company', s.company, 'licence', p->>'licence', 'phone', p->>'phone', 'email', p->>'email',
    'photo_path', p->>'photo_path', 'office', s.office, 'website', s.website, 'facebook', s.facebook, 'channels', p->'channels') end
  from public.site_profile s cross join public.site_profile_public() p where s.id
$$;
revoke all on function public.site_card_line(text), public.contact_card_public() from public, anon, authenticated;
grant execute on function public.contact_card_public() to service_role;

CREATE OR REPLACE FUNCTION public.report_look()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'header', (select jsonb_build_object('path', h.path, 'still', h.still_path, 'credit', h.credit, 'mime', h.mime_type) from public.header_clips h
                where h.archived_at is null order by (h.id = '7f3a5aac-d78e-4150-b36b-0b34b046f860'::uuid or h.title = 'Botanical gardens aerial') desc, h.is_default desc, h.sort_order, h.created_at limit 1),
    'review', (select jsonb_build_object('reviewer', r.reviewer, 'rating', r.rating, 'on', r.reviewed_on, 'body', r.body) from public.tim_reviews r
                where r.ticked and r.removed_at is null and r.rating = 5 order by (r.id = '6c0d5a35-0d60-43aa-8af9-dc35e2324651'::uuid) desc, r.reviewed_on desc, r.id limit 1),
    'contact', (select jsonb_build_object('name', p->>'name', 'licence', p->>'licence', 'phone', p->>'phone', 'email', p->>'email', 'photo_path', p->>'photo_path',
                  'about', jsonb_build_object('heading', left(coalesce(p->'about'->'tim'->>'heading', ''), 120), 'body', left(coalesce(p->'about'->'tim'->>'body', ''), 4000),
                    'image_path', p->'about'->'tim'->>'image_path'),
                  -- 112: what the page's "Save my contact" box says; none, and there is no box. The card itself comes from the contact-card function
                  'card', (select jsonb_build_object('role', k->>'role', 'company', k->>'company', 'office', k->>'office' <> '', 'whatsapp', exists (select 1 from jsonb_array_elements(k->'channels') c where c->>'key' = 'whatsapp')) from public.contact_card_public() k where k is not null))
                  from public.site_profile_public() p))
$function$;

CREATE OR REPLACE FUNCTION public.agent_site_profile_save(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare ch jsonb; seen text[] := '{}'; k text; v text; pic text := nullif(p->>'photo_path', ''); tab text; out_about jsonb := '{}'::jsonb; t jsonb; one text;   -- 112: one
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p is null or jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  if coalesce(p->>'email', '') <> '' and (p->>'email') !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'That email address does not look right'; end if;
  if coalesce(p->>'phone', '') <> '' and (p->>'phone') !~ '^\+?[0-9 ()-]{6,30}$' then raise exception 'That phone number does not look right'; end if;
  -- 112: what the contact card adds. A page from before it doesn't send them, and they then stay as they are
  foreach k in array array['role', 'company', 'office', 'website', 'facebook'] loop
    if not p ? k then continue; end if;
    one := public.site_card_line(p->>k);
    if length(one) > (case when k in ('office', 'website') then 200 else 80 end) then raise exception 'That is too long: %', k; end if;
    if k = 'website' and one <> '' and one !~ '^(https?://)?[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}(/[^[:space:]"''<>]*)?$' then raise exception 'That website does not look right'; end if;
    if k = 'facebook' and one <> '' and one !~ '^[A-Za-z0-9.]{3,50}$' then raise exception 'That Facebook page name does not look right'; end if;
    if k = 'facebook' and (lower(one) ~ '^(profile\.php|people|pages|share|groups|events|watch|(.*\.)?(facebook|fb)\.com)$' or one !~ '[A-Za-z0-9]') then raise exception 'That Facebook page name does not look right'; end if;
  end loop;
  if jsonb_typeof(coalesce(p->'channels', '[]'::jsonb)) <> 'array' then raise exception 'Not a list of ways to reach you'; end if;
  for ch in select value from jsonb_array_elements(coalesce(p->'channels', '[]'::jsonb)) loop
    k := ch->>'key'; v := btrim(coalesce(ch->>'value', ''));
    if k is null or k not in ('call', 'text', 'email', 'form', 'whatsapp', 'messenger', 'discord', 'telegram', 'signal') then raise exception 'Not a way to reach you: %', coalesce(k, ''); end if;
    if k = any (seen) then raise exception 'Each way to reach you once'; end if;
    seen := seen || k;
    if k in ('whatsapp', 'messenger', 'discord', 'telegram', 'signal') and v <> '' and not public.site_channel_value_ok(k, v) then raise exception 'That % detail does not look right', k; end if;
  end loop;
  foreach tab in array array['tim', 'agency'] loop
    t := coalesce(p->'about'->tab, '{}'::jsonb);
    if jsonb_typeof(t) <> 'object' then raise exception 'Not an About section'; end if;
    if coalesce(t->>'image_path', '') <> '' and (t->>'image_path') !~ '^about/[A-Za-z0-9._-]{1,80}$' then raise exception 'That About image is not in its folder'; end if;
    out_about := out_about || jsonb_build_object(tab, jsonb_build_object('heading', left(btrim(coalesce(t->>'heading', '')), 120), 'body', left(btrim(coalesce(t->>'body', '')), 6000), 'image_path', nullif(t->>'image_path', '')));
  end loop;
  update public.site_profile set name = left(btrim(coalesce(p->>'name', '')), 80), licence = left(btrim(coalesce(p->>'licence', '')), 160), phone = left(btrim(coalesce(p->>'phone', '')), 30),
    email = left(btrim(coalesce(p->>'email', '')), 254), photo_path = pic, about = out_about,
    role = case when p ? 'role' then public.site_card_line(p->>'role') else role end, company = case when p ? 'company' then public.site_card_line(p->>'company') else company end,   -- 112
    office = case when p ? 'office' then public.site_card_line(p->>'office') else office end, website = case when p ? 'website' then public.site_card_line(p->>'website') else website end,   -- 112
    facebook = case when p ? 'facebook' then public.site_card_line(p->>'facebook') else facebook end,   -- 112
    channels = (select coalesce(jsonb_agg(jsonb_build_object('key', e->>'key', 'on', coalesce((e->>'on')::boolean, false), 'value', btrim(coalesce(e->>'value', ''))) order by o), '[]'::jsonb)
                from jsonb_array_elements(coalesce(p->'channels', '[]'::jsonb)) with ordinality as x(e, o)),
    updated_by = coalesce(auth.jwt()->>'email', 'agent'), updated_at = now()
  where id;
  return (select to_jsonb(s) - 'updated_by' from public.site_profile s where id);
end $function$;

-- ── 2. Joining two goals: the reminder's own words ──
CREATE OR REPLACE FUNCTION public.double_plan(p_kind text, p_keep uuid, p_go uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare m text[] := '{}'; s text[] := '{}'; e text[] := '{}'; no text := ''; x text; n int; k int; kn text; gc public.crm_contacts; kc public.crm_contacts; kp public.properties; gp public.properties; gl public.leads; kl public.leads; r record; formal boolean; came text[]; had text[];
begin
  if p_kind = 'person' then
    kn := public.person_shown(p_keep);
    if public.person_formal(p_go) <> '' then no := 'The other record ' || public.person_formal(p_go) || ', so that one must be kept'; end if;
    select * into gc from public.crm_contacts where id = p_go; select * into kc from public.crm_contacts where id = p_keep;
    if btrim(coalesce(gc.notes, '')) <> '' then m := m || 'the note'::text; end if;
    select count(*) filter (where q.kind in ('mobile', 'phone')), count(*) filter (where q.kind = 'email') into n, k from public.crm_contact_methods q where q.contact_id = p_go
       and not exists (select 1 from public.crm_contact_methods z where z.contact_id = p_keep and z.value_norm = q.value_norm and (z.kind = q.kind or (z.kind in ('mobile', 'phone') and q.kind in ('mobile', 'phone'))));
    if n > 0 then m := m || public.double_n(n, 'number', 'numbers'); end if; if k > 0 then m := m || public.double_n(k, 'email', 'emails'); end if;
    select count(*) into n from public.leads g where g.contact_id = p_go or g.id in (select y.lead_id from public.lead_people y where y.contact_id = p_go); if n > 0 then m := m || public.double_n(n, 'goal', 'goals'); end if;
    select count(distinct y.communication_id) into n from public.crm_communication_links y where y.contact_id = p_go; if n > 0 then m := m || public.double_n(n, 'call or visit', 'calls and visits'); end if;
    select count(*) into n from public.crm_tasks y where y.contact_id = p_go and y.lead_id is null and y.done_at is null; if n > 0 then m := m || public.double_n(n, 'next step', 'next steps'); end if;
    if exists (select 1 from public.crm_profiles y where y.contact_id = p_go and y.lead_id is null and public.want_words(y) <> '') then m := m || 'what they want'::text; end if;
    select count(*) into n from public.property_documents y where y.contact_id = p_go; if n > 0 then m := m || public.double_n(n, 'photo or document', 'photos and documents'); end if;
    select count(distinct y.property_id) into n from public.crm_property_links y where y.contact_id = p_go and y.is_current; if n > 0 then m := m || public.double_n(n, 'home they are linked to', 'homes they are linked to'); end if;
    select count(*) into n from public.crm_relationships y where (y.from_contact_id = p_go and y.to_contact_id <> p_keep) or (y.to_contact_id = p_go and y.from_contact_id <> p_keep); if n > 0 then m := m || public.double_n(n, 'person around them', 'people around them'); end if;
    select count(*) into n from public.area_reports y where y.contact_id = p_go; if n > 0 then m := m || public.double_n(n, 'area report', 'area reports'); end if;
    select count(*) into n from public.outreach_rows y where y.contact_id = p_go; if n > 0 then m := m || public.double_n(n, 'letter or flyer', 'letters and flyers'); end if;   -- 103
    select count(*) into n from public.outreach_stops y where y.contact_id = p_go and y.lifted_at is null and y.kind = 'asked'; if n > 0 then m := m || public.double_n(n, 'request not to be contacted', 'requests not to be contacted'); end if;   -- 103
    if public.outreach_join_words(p_go, p_keep) <> '' then s := s || public.outreach_join_words(p_go, p_keep); end if;   -- 103
    if exists (select 1 from public.report_signups y where y.contact_id = p_go) then m := m || 'the sales report sign-up'::text; end if;
    if public.person_join_words(p_go, p_keep) <> '' then s := s || ('Where the two differ, ' || kn || ' keeps what is there and the other goes in the notes: ' || public.person_join_words(p_go, p_keep) || '.'); end if;
    if gc.marketing_consent = 'opted_out' or kc.marketing_consent = 'opted_out' or (kc.marketing_consent = 'opted_in' and (gc.status = 'do_not_contact' or exists (select 1 from public.crm_contact_methods y where y.contact_id = p_go and y.kind = 'email' and y.opted_out_at is not null))) or (gc.status = 'do_not_contact' and kc.status = 'deceased') then s := s || 'One of them said no to emails from you, so that stays a no.'::text; end if;
    if 'deceased' in (gc.status, kc.status) then s := s || 'Stays marked as having died.'::text; elsif 'do_not_contact' in (gc.status, kc.status) then s := s || 'Stays marked do not contact.'::text; end if;
    for r in select split_part(q.address, ',', 1) ad from public.property_people y join public.property_people z on z.property_id = y.property_id and z.contact_id = p_keep and z.role <> 'former' join public.properties q on q.id = y.property_id where y.contact_id = p_go and y.role <> 'former' group by q.address order by q.address loop
      s := s || ('Both are on the file for ' || coalesce(nullif(btrim(r.ad), ''), 'a home with no address yet') || ', so it lists the same person twice until you take one off there.'); end loop;
    e := array(select distinct q.value_norm from public.crm_contact_methods q where q.contact_id in (p_go, p_keep) and q.kind = 'email' and coalesce(q.value_norm, '') <> '' and q.got is distinct from 'found' order by 1);   -- as qa_mine reads them
  elsif p_kind = 'home' then
    select * into gp from public.properties where id = p_go; select * into kp from public.properties where id = p_keep;
    x := public.home_block_short(p_go);
    if x <> '' then no := x || ' (the other one), so that one must be kept';
    elsif kp.profile_only and not gp.profile_only then no := 'The other one is a property file, so that one must be kept';
    elsif public.home_holds(p_go, 'agreement') and not public.home_holds(p_keep, 'agreement') then no := 'The other one has a draft agreement, so that one must be kept';   -- these three write onto their own file as they are saved
    elsif public.home_holds(p_go, 'visit') and not public.home_holds(p_keep, 'visit') then no := 'The other one has a First visit or rooms, so that one must be kept';
    elsif public.home_holds(p_go, 'check') and not public.home_holds(p_keep, 'check') then no := 'The other one has a disclosures check, so that one must be kept';
    elsif public.home_holds(p_go, 'buyers') and not public.home_holds(p_keep, 'buyers') then no := 'The other one has a buyer plan, so that one must be kept'; end if;
    formal := public.property_remove_block(p_keep) <> '';
    select count(*) filter (where d.kind = 'Photo'), count(*) filter (where d.kind is distinct from 'Photo') into n, k from public.property_documents d where d.property_id = p_go;
    if n > 0 then m := m || public.double_n(n, 'photo', 'photos'); end if; if k > 0 then m := m || public.double_n(k, 'document', 'documents'); end if;
    select count(*) into n from public.leads g where g.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'goal', 'goals'); end if;
    select count(*) into n from public.property_people y where y.property_id = p_go and y.role <> 'former' and not public.home_person_there(p_keep, y.id);
    if n > 0 then m := m || public.double_n(n, 'person', 'people'); if formal then s := s || 'People come across as a contact, not an owner, because this file has something signed or sent.'::text; end if; end if;
    select string_agg(coalesce(nullif(btrim(y.legal_name), ''), nullif(btrim(y.pref_name), ''), y.email), ' and ' order by y.position), count(*) into x, n from public.property_people y where y.property_id = p_go and y.role <> 'former' and public.home_person_there(p_keep, y.id, true);
    if x is not null then s := s || (x || case when n = 1 then ' is already on the one you keep, so is not added again.' else ' are already on the one you keep, so are not added again.' end); end if;
    select string_agg(coalesce(nullif(btrim(y.legal_name), ''), nullif(btrim(y.pref_name), ''), y.email), ' and ' order by y.position), count(*) into x, n from public.property_people y where y.property_id = p_go and y.role <> 'former' and public.home_person_there(p_keep, y.id) and not public.home_person_there(p_keep, y.id, true);
    if x is not null then s := s || (x || case when n = 1 then ' was taken off the one you keep, so is not added again.' else ' were taken off the one you keep, so are not added again.' end); end if;
    -- a way to reach someone that only the other file has is said, never added for him: an email on a file opens it
    for r in select coalesce(nullif(btrim(g.legal_name), ''), nullif(btrim(g.pref_name), ''), 'Someone on both') nm, case when btrim(coalesce(g.email, '')) <> '' and not bool_or(btrim(coalesce(z.email, '')) <> '') then btrim(g.email) end em,
               case when btrim(coalesce(g.phone, '')) <> '' and not bool_or(btrim(coalesce(z.phone, '')) <> '') then btrim(g.phone) end ph
               from public.property_people g join public.property_people z on z.property_id = p_keep and z.role <> 'former' and ((g.contact_id is not null and z.contact_id = g.contact_id) or (btrim(g.email) <> '' and lower(btrim(z.email)) = lower(btrim(g.email)))
                 or (btrim(g.legal_name) <> '' and public.norm_name(z.legal_name) = public.norm_name(g.legal_name) and (btrim(g.email) = '' or btrim(z.email) = '')))
              where g.property_id = p_go and g.role <> 'former' group by g.id, g.legal_name, g.pref_name, g.email, g.phone, g.position order by g.position, g.id loop
      if r.em is not null or r.ph is not null then s := s || ('For ' || r.nm || ', the one you keep has no ' || concat_ws(' or ', case when r.em is not null then 'email' end, case when r.ph is not null then 'phone number' end) || '. The other one has ' || concat_ws(' and ', r.em, r.ph) || ': add it yourself if you want it there.'); end if;
    end loop;
    select count(distinct y.communication_id) into n from public.crm_communication_links y where y.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'call or visit', 'calls and visits'); end if;
    select count(*) into n from public.crm_tasks y where y.property_id = p_go and y.lead_id is null and y.done_at is null; if n > 0 then m := m || public.double_n(n, 'next step', 'next steps'); end if;
    if exists (select 1 from public.crm_profiles y where y.property_id = p_go and public.want_words(y) <> '') then m := m || 'what they want'::text; end if;
    select count(*) into n from public.qa_answers x1 where x1.property_id = p_go and not exists (select 1 from public.qa_answers y where y.property_id = p_keep and y.question_key = x1.question_key and y.contact_id is not distinct from x1.contact_id);
    if n > 0 then m := m || public.double_n(n, 'answer you filled in', 'answers you filled in'); end if;
    select count(*) into n from public.qa_answers x1 where x1.property_id = p_go and exists (select 1 from public.qa_answers y where y.property_id = p_keep and y.question_key = x1.question_key and y.contact_id is not distinct from x1.contact_id);
    if n > 0 then s := s || (case when n = 1 then 'One answer is on both. The other one''s stays' else n || ' answers are on both. The other one''s stay' end || ' on the file in Removed.'); end if;
    select count(*) into n from public.appraisal_views y where y.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'draft appraisal', 'draft appraisals'); end if;
    select count(*) into n from public.area_reports y where y.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'area report', 'area reports'); end if;
    -- 108: the homes he tied to it. One both are tied to is said with the words that come off, since the ones on the home kept stand
    select count(*) into n from public.property_ties y cross join lateral (select case when y.property_id = p_go then y.other_id else y.property_id end o) q where y.ended_at is null and p_go in (y.property_id, y.other_id) and q.o <> p_keep and not public.property_is_removed(q.o)   -- 108
       and not exists (select 1 from public.property_ties z where z.ended_at is null and p_keep in (z.property_id, z.other_id) and q.o in (z.property_id, z.other_id)); if n > 0 then m := m || public.double_n(n, 'tie to another home', 'ties to other homes'); end if;   -- 108
    for r in select q.w, coalesce(nullif(btrim(h.address), ''), 'a home with no address yet') ad from public.property_ties y cross join lateral (select case when y.property_id = p_go then y.other_id else y.property_id end o, rtrim(y.words, '. ') w) q join public.properties h on h.id = q.o where y.ended_at is null and p_go in (y.property_id, y.other_id) and not public.property_is_removed(q.o)   -- 108
               and exists (select 1 from public.property_ties z where z.ended_at is null and p_keep in (z.property_id, z.other_id) and q.o in (z.property_id, z.other_id) and q.o <> p_keep) order by h.address, y.id loop   -- 108
      s := s || ('Both are tied to ' || r.ad || '. The words on the one you keep stay, and the other one''s come off: ' || r.w || '.'); end loop;   -- 108
    if exists (select 1 from public.property_ties y where y.ended_at is null and p_go in (y.property_id, y.other_id) and p_keep in (y.property_id, y.other_id)) then s := s || 'The two are tied to each other. That tie comes off.'::text; end if;   -- 108
    -- only one of these to a home: the one kept keeps its own
    if no = '' and public.home_holds(p_go, 'buyers') then s := s || 'Both have a buyer plan. The other one''s stays on the file in Removed.'::text; end if;
    if no = '' and public.campaign_package_there(p_go) then s := s || (case when public.campaign_package_there(p_keep) then 'Both have a marketing package. The other one''s stays on the file in Removed.'
      else 'The marketing package chosen on the other one stays on the file in Removed. Choose it again on the one you keep.' end); end if;   -- 098
    if no = '' and public.home_holds(p_go, 'visit') then s := s || 'Both have a First visit or rooms. The other one''s stay on the file in Removed.'::text; end if;
    if no = '' and exists (select 1 from public.agreements y where y.property_id = p_go) then s := s || 'Both have an agreement started. The other one''s draft stays on the file in Removed.'::text; end if;
    if exists (select 1 from public.prelistings y where y.property_id = p_go) then
      if public.home_holds(p_keep, 'appointment') then s := s || 'Both have an appointment. The other one''s stays on the file in Removed.'::text;
      elsif public.home_appointment_off(p_keep, p_go) <> '' then s := s || ('The other one''s appointment is with ' || public.home_appointment_off(p_keep, p_go) || ', who was taken off the one you keep, so it stays on the file in Removed.');
      else m := m || 'the appointment'::text; came := array(select lower(btrim(y.contact_email)) from public.prelistings y where y.property_id = p_go and btrim(coalesce(y.contact_email, '')) <> '' and y.status <> 'closed' and y.created_at >= coalesce(kp.cycle_at, '-infinity')); end if; end if;
    -- who could open the one he keeps once signed in: said whenever the join adds an email to it, by a person or by the appointment
    had := array(select lower(btrim(y.email)) from public.property_people y where y.property_id = p_keep and y.role <> 'former' and btrim(coalesce(y.email, '')) <> '' union select lower(btrim(y.contact_email)) from public.prelistings y where y.property_id = p_keep and btrim(coalesce(y.contact_email, '')) <> '' and y.status <> 'closed' and y.created_at >= coalesce(kp.cycle_at, '-infinity'));
    came := coalesce(came, '{}') || array(select lower(btrim(y.email)) from public.property_people y where y.property_id = p_go and y.role <> 'former' and btrim(coalesce(y.email, '')) <> '' and not public.home_person_there(p_keep, y.id));
    if not came <@ had then e := array(select distinct x1 from unnest(had || came) x1 order by 1); end if;
    if no = '' and public.home_holds(p_go, 'check') then s := s || 'Both have a disclosures check. The other one''s stays on the file in Removed.'::text; end if;
    select count(*) into n from public.timeline_steps t join public.property_timelines tl on tl.id = t.timeline_id where tl.property_id = p_go;
    if n > 0 then s := s || ('Each has its own timeline. The other one''s, with ' || public.double_n(n, 'step', 'steps') || ', stays on the file in Removed.'); end if;
    if exists (select 1 from public.property_fact_values y where y.property_id = p_go) or exists (select 1 from public.council_lookups y where y.property_id = p_go) or gp.found <> '{}'::jsonb
       or gp.description <> '{}'::jsonb or gp.disclosures <> '{}'::jsonb or btrim(coalesce(gp.title_ref, '')) <> '' then
      s := s || 'The facts about the home (rooms, title, council details) stay as they are on the one you keep. The other one''s stay on the file in Removed.'::text; end if;
    if public.sales_prop_key(gp.address) is not null and public.sales_prop_key(kp.address) is null and exists (select 1 from public.property_notes y where y.prop_key = public.sales_prop_key(gp.address) and y.removed_at is null) then
      s := s || 'The one you keep has no suburb. Its notes are kept under the full address, so add the suburb to see them there.'::text; end if;
  else
    select * into gl from public.leads where id = p_go; select * into kl from public.leads where id = p_keep;
    if btrim(gl.notes) <> '' or btrim(gl.said) <> '' then m := m || 'the notes'::text; end if;
    select count(*) into n from public.property_notes y where y.lead_id = p_go; if n > 0 then m := m || public.double_n(n, 'note about the home', 'notes about the home'); end if;
    select count(distinct y.communication_id) into n from public.crm_communication_links y where y.lead_id = p_go; if n > 0 then m := m || public.double_n(n, 'call or visit', 'calls and visits'); end if;
    select count(*) into n from public.crm_tasks y where y.lead_id = p_go and y.done_at is not null; if n > 0 then m := m || public.double_n(n, 'step done', 'steps done'); end if;
    if exists (select 1 from public.crm_tasks y where y.lead_id = p_go and y.done_at is null) then
      if exists (select 1 from public.crm_tasks y where y.lead_id = p_keep and y.done_at is null) then s := s || (case when exists (select 1 from public.crm_tasks y where y.lead_id = p_go and y.done_at is null and y.source = 'diary' and y.communication_id is not null) then 'Both have a next step. The one you keep stays, and the other stays with its diary entry.'
        when exists (select 1 from public.crm_tasks y where y.lead_id = p_go and y.done_at is null and y.source like 'report\_trail:%') then 'Both have a next step. The one you keep stays. The other is an automatic reminder, so it is ticked off.' else 'Both have a next step. The one you keep stays, and the other goes in the notes.' end);   -- 109, 112: the automatic reminder
      else m := m || 'the next step'::text; end if; end if;
    select count(*) into n from public.lead_people y where y.lead_id = p_go and not exists (select 1 from public.lead_people z where z.lead_id = p_keep and z.contact_id = y.contact_id); if n > 0 then m := m || public.double_n(n, 'more person', 'more people'); end if;
    if exists (select 1 from public.crm_profiles y where y.lead_id = p_go and public.want_words(y) <> '') then
      if exists (select 1 from public.crm_profiles y where y.lead_id = p_keep) then s := s || 'Both say what they want. The one you keep stays, and the other goes in the notes.'::text; else m := m || 'what they want'::text; end if; end if;
    select count(*) into n from public.area_reports y where y.lead_id = p_go; if n > 0 then m := m || public.double_n(n, 'area report', 'area reports'); end if;
    select count(*) into n from public.outreach_rows y where y.lead_id = p_go; if n > 0 then m := m || public.double_n(n, 'letter or flyer', 'letters and flyers'); end if;   -- 103
    if gl.lockedon_added_at is not null then s := s || 'Nothing on LockedOn changes.'::text; end if;
  end if;
  if no = '' then
    x := public.double_strangers(p_kind, p_go);
    if x <> '' then no := 'The other one is also used by something newer that joining doesn''t know about yet (' || x || '), so it can''t be joined into this one'; end if;
  end if;
  return jsonb_build_object('ok', no = '', 'why', no, 'moves', to_jsonb(m), 'stays', to_jsonb(s), 'emails', to_jsonb(e));
end $function$;

-- ── 3. "Same person" keeps "I've connected" ──
CREATE OR REPLACE FUNCTION public.person_join_take(p_link uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare l public.person_links; who uuid[]; them uuid[]; pps uuid[]; pls uuid[]; pid uuid; nm text;
begin
  for i in 1 .. 8 loop
    begin
      select * into l from public.person_links where id = p_link for update nowait;
      if l.id is null or l.doubt is null or l.doubt_contact_id is null then return; end if;   -- nothing to join: agent_person_link_resolve says why
      who := array[l.contact_id, l.doubt_contact_id]; them := '{}'; pid := null; nm := null;
      perform 1 from public.crm_contacts where id = any (who) for update nowait;
      -- their links, and the open questions that name the newer one (083 answers those, or has them name the one kept)
      perform 1 from public.person_links where contact_id = any (who) or (doubt_contact_id = l.contact_id and doubt is not null) for update nowait;
      perform 1 from public.crm_contact_methods where contact_id = any (who) for update nowait;
      perform 1 from public.crm_property_links where contact_id = any (who) for no key update nowait;
      perform 1 from public.crm_profiles where contact_id = any (who) for no key update nowait;
      perform 1 from public.qa_answers where contact_id = any (who) for no key update nowait;
      perform public.outreach_join_take(l.contact_id, l.doubt_contact_id);   -- 103: their letters and any "do not contact", with every letter it will hold back
      -- 107: LockedOn's rows about either, and the runs that name them (lockedon_join). Every import and message holds this lock from its start, so none is under way
      if not pg_try_advisory_xact_lock(hashtext('lockedon')) then raise exception using errcode = 'lock_not_available', message = 'LockedOn is busy'; end if;   -- 107
      perform 1 from public.lockedon_records where contact_id = any (who) or position(l.contact_id::text in asks::text || fields::text) > 0 for update nowait;   -- 107
      perform 1 from public.lockedon_runs where undone_at is null and position(l.contact_id::text in made::text) + position(l.doubt_contact_id::text in made::text) > 0 for update nowait;   -- 107
      -- the places the links are to (agent_lead_use_record holds a place, then its links), and the picture picked for the newer one
      perform 1 from public.properties where id = l.property_id or id in (select x.property_id from public.crm_property_links x where x.contact_id = l.contact_id) for key share nowait;
      perform 1 from public.property_documents d where d.id = (select c.card_doc_id from public.crm_contacts c where c.id = l.contact_id) for key share nowait;
      -- the newer one's own rows on files and Questions before we meet: person_carry_no (083) takes them for the archive, by contact_take (072)
      pps := array(select x.source_id from public.person_links x where x.contact_id = l.contact_id and x.source = 'property_people');
      pls := array(select x.source_id from public.person_links x where x.contact_id = l.contact_id and x.source = 'prelisting');
      perform 1 from public.prelistings where id = any (pls) for no key update nowait;
      perform 1 from public.properties where id in (select pl.property_id from public.prelistings pl where pl.id = any (pls)) for no key update nowait;
      -- the row the question is about, and for an agreement the file's rows its save writes too (agreement_person_after)
      if l.source = 'agreement_people' then
        perform 1 from public.agreement_people where id = l.source_id for no key update nowait;
        select a.property_id, y.legal_name into pid, nm from public.agreement_people y join public.agreements a on a.id = y.agreement_id where y.id = l.source_id;
        pps := pps || array(select x.id from public.property_people x where x.property_id = pid);
        perform 1 from public.property_timelines where property_id = pid and closed_at is null for no key update nowait;   -- 098's campaign_person_off notes there when that save gives a row on the file another name
      elsif l.source = 'ql_listing' then perform 1 from public.ql_listings where id = l.source_id for no key update nowait;
      elsif l.source in ('lead', 'lead_person') then
        -- lead_person_join: this lead and any other either is on or told Tim about, and what goes with the duplicate
        perform 1 from public.leads x where x.contact_id = any (who) or x.told_by_contact_id = any (who) or (l.source = 'lead' and x.id = l.source_id)
          or x.id in (select y.lead_id from public.lead_people y where y.contact_id = any (who) or y.id = l.source_id) for no key update nowait;
        perform 1 from public.lead_people where contact_id = any (who) or id = l.source_id for update nowait;
        perform 1 from public.crm_relationships where from_contact_id = any (who) or to_contact_id = any (who) for no key update nowait;
        perform 1 from public.crm_tasks where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.crm_communication_links where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.property_documents where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.area_reports where contact_id = l.contact_id for no key update nowait;   -- 086's, moved by 097's person_join_rest
      end if;
      if l.source = 'met' or exists (select 1 from public.crm_communication_links x join public.crm_communications m on m.id = x.communication_id where x.contact_id = l.contact_id and m.met is not null) then   -- 101: from here to its end, what met_person_join writes, wherever the question came from
        perform 1 from public.leads x where x.contact_id = any (who) or x.told_by_contact_id = l.contact_id or x.id in (select y.lead_id from public.lead_people y where y.contact_id = l.contact_id) for no key update nowait;   -- 112: any (who): the kept one's goals too, whose connected day lead_person_join may work out again
        perform 1 from public.lead_people where lead_id in (select y.lead_id from public.lead_people y where y.contact_id = l.contact_id) for update nowait;
        perform 1 from public.crm_relationships where from_contact_id = any (who) or to_contact_id = any (who) for no key update nowait;
        perform 1 from public.crm_tasks where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.crm_communication_links where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.property_documents where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.area_reports where contact_id = l.contact_id for no key update nowait;
        -- whoever their goals are connected with (lead_stamp_connected writes that person)
        perform 1 from public.crm_contacts where id in (select x.contact_id from public.leads x where x.contact_id is not null and x.id in (select y.lead_id from public.lead_people y where y.contact_id = l.contact_id)) for update nowait;
      end if;   -- 101
      perform 1 from public.property_people where id = any (pps) for no key update nowait;
      perform 1 from public.person_links where source = 'property_people' and source_id = any (pps) for update nowait;
      -- an agreement: whoever the file's rows are linked to, and their links to places (merge_property_person saves the file's row, and
      -- person_link_pp then writes its person: their names, a number, their link to the place). A goal: whoever it is connected with, who may be
      -- neither of the two (lead_stamp_connected writes the day they became a contact)
      if l.source in ('agreement_people', 'lead', 'lead_person') then
        if l.source = 'agreement_people' then them := array(select x.contact_id from public.person_links x where x.source = 'property_people' and x.source_id = any (pps) union select x.contact_id from public.property_people x where x.id = any (pps) and x.contact_id is not null);
        else them := array(select x.contact_id from public.leads x where x.contact_id is not null and x.id = case when l.source = 'lead' then l.source_id else (select y.lead_id from public.lead_people y where y.id = l.source_id) end); end if;
        perform 1 from public.crm_contacts where id = any (them) for update nowait;
        perform 1 from public.crm_property_links where contact_id = any (them) for no key update nowait;
      end if;
      -- person_find's own lock for each email of theirs (and for an agreement the emails on its rows, and its name): someone being found by it
      -- now is linked first, or is found after the join
      if exists (select 1 from (select pg_try_advisory_xact_lock(hashtext('lw0-person:' || k.v)) as got from (
              select m.value_norm as v from public.crm_contact_methods m where m.contact_id = any (who || them) and m.kind = 'email'
              union select lower(trim(y.email)) from public.agreement_people y where l.source = 'agreement_people' and y.id = l.source_id and trim(coalesce(y.email, '')) <> ''
              union select lower(trim(x.email)) from public.property_people x where x.id = any (pps) and trim(coalesce(x.email, '')) <> ''
              union select pid::text || ':' || public.norm_name(nm) where pid is not null and trim(coalesce(nm, '')) <> '') k offset 0) q where not q.got) then
        raise exception using errcode = 'lock_not_available', message = 'An email is busy';
      end if;
      return;
    exception when lock_not_available then
      if i = 8 then raise exception 'Busy, try again'; end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
end 
$function$;

CREATE OR REPLACE FUNCTION public.lead_person_join(p_lead uuid, p_dup uuid, p_target uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare d public.lead_people; t public.lead_people; l public.leads; gone boolean; up boolean; lid uuid; ranks constant text[] := array['lead', 'contact', 'customer', 'client'];   -- 097: w, said and dt went with the last part. 112: up, lid, ranks
begin
  if p_lead is null or p_dup is null or p_target is null or p_dup = p_target then return; end if;
  perform 1 from public.crm_contacts where id in (p_dup, p_target) order by id for update;   -- 063: a file being filed with either waits for the join, and the join for it
  select * into l from public.leads where id = p_lead;
  -- 112: "I've connected" on either is never lost: the one kept has the higher standing and the earlier day, before the goal's connected day is worked out
  -- from them (Possible doubles has done it already, so this then changes nothing). Someone only met is a contact with no day: that alone doesn't
  -- make a lead a contact, as nobody has tapped "I've connected"
  update public.crm_contacts kp set contact_since = least(kp.contact_since, gn.contact_since), relationship = gn.best
    from (select x.contact_since, case when array_position(ranks, x.relationship) > array_position(ranks, y.relationship) and (x.relationship <> 'contact' or x.contact_since is not null) then x.relationship else y.relationship end as best
            from public.crm_contacts x, public.crm_contacts y where x.id = p_dup and y.id = p_target) gn
   where kp.id = p_target and (least(kp.contact_since, gn.contact_since) is distinct from kp.contact_since or gn.best is distinct from kp.relationship);
  up := found and exists (select 1 from public.crm_contacts x where x.id = p_target and x.relationship <> 'lead');   -- two leads stay leads: only the day moves
  select * into d from public.lead_people where lead_id = p_lead and contact_id = p_dup for update;
  select * into t from public.lead_people where lead_id = p_lead and contact_id = p_target for update;
  if d.id is not null and t.id is not null then
    -- both are on this lead: the duplicate's row (and its person_links row, which may be the doubt being resolved) becomes the
    -- target's; the target's own second row goes
    delete from public.person_links where source = 'lead_person' and source_id = t.id;
    delete from public.lead_people where id = t.id;
    update public.lead_people set contact_id = p_target, part = t.part, connect_first = d.connect_first or t.connect_first where id = d.id;
  elsif d.id is not null then
    update public.lead_people set contact_id = p_target where id = d.id;
  end if;
  update public.person_links set contact_id = p_target, updated_at = now() where source = 'lead_person' and source_id = d.id and contact_id = p_dup;
  update public.person_links set contact_id = p_target, updated_at = now() where source = 'lead' and source_id = p_lead and contact_id = p_dup;
  update public.leads set contact_id = p_target where id = p_lead and contact_id = p_dup;
  if l.status = 'open' or exists (select 1 from public.crm_contacts x where x.id = p_target and x.relationship <> 'lead') then   -- 112: a goal closed while connected keeps its day when the one kept is a lead
  perform public.lead_stamp_connected(p_lead);   -- (R2) joined onto a contact: the goal is connected
  end if;   -- 112
  if up then   -- 112: and their other open goals. A closed one stays as it closed, as "I've connected" leaves it
    for lid in select x.id from public.leads x where x.contact_id = p_target and x.id <> p_lead and x.status = 'open' order by x.id loop perform public.lead_stamp_connected(lid); end loop;
  end if;
  update public.leads set told_by_contact_id = p_target where id = p_lead and told_by_contact_id = p_dup;
  update public.crm_tasks set contact_id = p_target where lead_id = p_lead and contact_id = p_dup;
  update public.crm_communication_links x set contact_id = p_target where x.contact_id = p_dup and (x.lead_id = p_lead or exists (select 1 from public.crm_communication_links z where z.communication_id = x.communication_id and z.lead_id = p_lead))   -- 109: a diary entry tags the person and the lead apart
     and not exists (select 1 from public.crm_communication_links y where y.communication_id = x.communication_id and y.contact_id = p_target
                      and coalesce(y.property_id, '00000000-0000-0000-0000-000000000000') = coalesce(x.property_id, '00000000-0000-0000-0000-000000000000') and y.role = x.role);
  -- this goal's own "what they want" belongs to the goal
  update public.crm_profiles set contact_id = p_target where lead_id = p_lead and contact_id = p_dup;
  -- an owner link the duplicate had from this lead's place goes to the target (never reviving a link a file ended)
  if l.property_id is not null and exists (select 1 from public.crm_property_links o where o.contact_id = p_dup and o.property_id = l.property_id and o.role = 'owner' and o.is_current and o.source = 'lead') then
    insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source) values (p_target, l.property_id, 'owner', true, current_date, 'lead')
    on conflict (contact_id, property_id, role) do update set
      is_current = case when x.source = 'lead' then true else x.is_current end,
      ended_on = case when x.source = 'lead' then null else x.ended_on end;
    -- (F3) and the duplicate's own ends, unless another goal of theirs is at the same place
    if not exists (select 1 from public.lead_people x join public.leads o on o.id = x.lead_id where x.contact_id = p_dup and o.property_id = l.property_id) then
      update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = p_dup and property_id = l.property_id and role = 'owner' and source = 'lead';
    end if;
  end if;
  -- (F1) the same test the resolve uses to archive the duplicate: nothing left that names them
  gone := not exists (select 1 from public.person_links x where x.contact_id = p_dup) and not exists (select 1 from public.aml_files x where x.contact_id = p_dup);
  if not gone then return; end if;
  perform public.person_join_rest(p_lead, p_dup, p_target);   -- 097: the same lines, now a function of their own
end $function$;
